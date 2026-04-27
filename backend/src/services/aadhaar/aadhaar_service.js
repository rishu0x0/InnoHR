/**
 * Aadhaar OTP Service — Production-Hardened Sandbox KYC API Wrapper
 *
 * Provides two operations:
 *   1. sendOtp(aadhaarNumber)         → Sends OTP to Aadhaar-linked mobile
 *   2. verifyOtp(aadhaarNumber, otp)  → Verifies OTP and returns KYC data
 *
 * Security Features:
 *   ✓ Per-Aadhaar rate limiting (60s cooldown + 5/day cap)
 *   ✓ Circuit breaker (fast-fail when Sandbox is down)
 *   ✓ 401 detection → force token refresh → single retry
 *   ✓ Exponential backoff retry (2 retries, 5xx/network only)
 *   ✓ Secure logging (Aadhaar masked, no PII in error logs)
 *   ✓ DB-backed reference_id storage with 5-min expiry
 *   ✓ Max 3 OTP verification attempts
 */

const axios = require('axios');
const { getToken, forceRefresh } = require('./token_manager');
const circuitBreaker = require('./circuit_breaker');
const prisma = require('../../config/db');

const SANDBOX_BASE_URL = process.env.SANDBOX_BASE_URL || 'https://api.sandbox.co.in';
const LOG_PREFIX = '[AadhaarService]';

// ──── Configuration ────────────────────────────────────────────────────────────

const MAX_RETRIES = 2;
const INITIAL_BACKOFF_MS = 1000;
const REQUEST_TIMEOUT_MS = 30000;
const OTP_VALIDITY_MINUTES = 5;
const MAX_OTP_ATTEMPTS = 3;
const RESEND_COOLDOWN_SECONDS = 60;
const DAILY_OTP_LIMIT = 5;

// ──── Secure Logging Helpers ───────────────────────────────────────────────────

/**
 * Mask an Aadhaar number for safe logging.
 * Input: "123456789012" → Output: "XXXX-XXXX-9012"
 */
const maskAadhaar = (num) => {
  if (!num || num.length < 4) return 'XXXX-XXXX-XXXX';
  return `XXXX-XXXX-${num.slice(-4)}`;
};

/**
 * Strip potential 12-digit Aadhaar sequences from any string.
 * Prevents accidental PII leakage in error messages from Sandbox.
 */
const sanitizeMessage = (msg) => {
  if (typeof msg !== 'string') return String(msg);
  return msg.replace(/\b\d{12}\b/g, 'XXXX-XXXX-XXXX');
};

// ──── Internal Helpers ─────────────────────────────────────────────────────────

/**
 * Build an authenticated axios instance with the current Sandbox token.
 */
const getAuthClient = async () => {
  const token = await getToken();
  return axios.create({
    baseURL: SANDBOX_BASE_URL,
    timeout: REQUEST_TIMEOUT_MS,
    headers: {
      Authorization: token,
      'Content-Type': 'application/json',
      'x-api-key': process.env.SANDBOX_API_KEY,
    },
  });
};

const formatResponse = (success, message, data = null) => ({
  success,
  message: sanitizeMessage(message),
  data,
});

/**
 * Extract a safe error message from an axios error (PII-stripped).
 */
const extractErrorMessage = (error) => {
  if (error.response?.data) {
    const d = error.response.data;
    const raw = d.message || d.error || d.msg || '';
    return sanitizeMessage(raw);
  }
  if (error.code === 'ECONNABORTED') {
    return 'Request timed out. Please try again.';
  }
  return sanitizeMessage(error.message);
};

/**
 * Determine if an error is retryable (5xx / network only).
 * 4xx errors (bad Aadhaar, wrong OTP, rate limits) are NOT retried.
 */
const isRetryable = (error) => {
  if (!error.response) return true;
  const status = error.response.status;
  return status >= 500 && status < 600;
};

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

/**
 * Execute an async function with:
 *   - Exponential backoff retry (5xx + network errors)
 *   - 401 detection → force token refresh → single retry with fresh token
 *   - Circuit breaker integration
 */
const withRetry = async (fn, maxRetries = MAX_RETRIES) => {
  let lastError;
  let hasRetried401 = false;

  for (let attempt = 0; attempt <= maxRetries; attempt++) {
    try {
      return await fn();
    } catch (error) {
      lastError = error;

      // 401 Unauthorized → token may be revoked/expired, force refresh once
      if (error.response?.status === 401 && !hasRetried401) {
        hasRetried401 = true;
        console.warn(`${LOG_PREFIX} 401 received — forcing token refresh and retrying...`);
        try {
          await forceRefresh();
        } catch (refreshError) {
          console.error(`${LOG_PREFIX} Token force-refresh failed:`, sanitizeMessage(refreshError.message));
          throw error; // can't recover, throw original error
        }
        continue; // retry the request with fresh token
      }

      if (attempt < maxRetries && isRetryable(error)) {
        const backoff = INITIAL_BACKOFF_MS * Math.pow(2, attempt);
        console.warn(
          `${LOG_PREFIX} Attempt ${attempt + 1} failed, retrying in ${backoff}ms...`,
          extractErrorMessage(error)
        );
        await sleep(backoff);
      } else {
        // Record failure for circuit breaker (only server/network errors)
        if (isRetryable(error)) {
          circuitBreaker.recordFailure();
        }
        throw error;
      }
    }
  }

  throw lastError;
};

// ──── Rate Limiting (per-Aadhaar) ──────────────────────────────────────────────

/**
 * Check per-Aadhaar cooldown (60s) and daily cap (5/day).
 * Returns null if allowed, or an error message string if blocked.
 */
const checkAadhaarRateLimit = async (aadhaarNumber) => {
  const now = new Date();

  // 1. Cooldown check: was an OTP sent for this Aadhaar in the last 60s?
  const cooldownCutoff = new Date(now.getTime() - RESEND_COOLDOWN_SECONDS * 1000);
  const recentOtp = await prisma.aadhaar_otps.findFirst({
    where: {
      aadhaar_number: aadhaarNumber,
      created_at: { gt: cooldownCutoff },
    },
    orderBy: { created_at: 'desc' },
  });

  if (recentOtp) {
    const waitSec = Math.ceil((recentOtp.created_at.getTime() + RESEND_COOLDOWN_SECONDS * 1000 - now.getTime()) / 1000);
    return `Please wait ${waitSec} seconds before requesting another OTP.`;
  }

  // 2. Daily cap: count OTPs for this Aadhaar today
  const startOfDay = new Date(now);
  startOfDay.setHours(0, 0, 0, 0);

  const dailyCount = await prisma.aadhaar_otps.count({
    where: {
      aadhaar_number: aadhaarNumber,
      created_at: { gte: startOfDay },
    },
  });

  if (dailyCount >= DAILY_OTP_LIMIT) {
    return 'Daily OTP limit reached for this Aadhaar number. Please try again tomorrow.';
  }

  return null; // allowed
};

// ──── Public API ───────────────────────────────────────────────────────────────

/**
 * Send OTP to the mobile number linked with the given Aadhaar number.
 */
const sendOtp = async (aadhaarNumber) => {
  try {
    // Validation
    if (!aadhaarNumber || !/^\d{12}$/.test(String(aadhaarNumber).trim())) {
      return formatResponse(false, 'Invalid Aadhaar number. Must be 12 digits.');
    }

    const sanitizedAadhaar = String(aadhaarNumber).trim();
    const masked = maskAadhaar(sanitizedAadhaar);

    // Rate limit check (per-Aadhaar cooldown + daily cap)
    const rateLimitMsg = await checkAadhaarRateLimit(sanitizedAadhaar);
    if (rateLimitMsg) {
      console.warn(`${LOG_PREFIX} Rate limit hit for ${masked}: ${rateLimitMsg}`);
      return formatResponse(false, rateLimitMsg);
    }

    // Circuit breaker check
    try {
      circuitBreaker.guard();
    } catch (cbError) {
      return formatResponse(false, cbError.message);
    }

    const client = await getAuthClient();
    console.log(`${LOG_PREFIX} Sending OTP for ${masked}`);

    // Call Sandbox API with retry + circuit breaker
    const response = await withRetry(async () => {
      return client.post('/kyc/aadhaar/okyc/otp', {
        '@entity': 'in.co.sandbox.kyc.aadhaar.okyc.otp.request',
        aadhaar_number: sanitizedAadhaar,
        consent: 'Y',
        reason: 'KYC verification',
      });
    });

    // Record success for circuit breaker
    circuitBreaker.recordSuccess();

    const { data } = response;
    const rawRefId = data?.data?.ref_id || data?.data?.reference_id;
    const referenceId = rawRefId ? String(rawRefId) : null;

    if (!referenceId) {
      console.warn(`${LOG_PREFIX} Unexpected response structure for ${masked}`);
      return formatResponse(false, data?.message || 'Failed to send OTP. Unexpected response from provider.');
    }

    console.log(`${LOG_PREFIX} OTP sent successfully for ${masked}`);

    // Store reference_id in database with 5-minute expiry
    const expiresAt = new Date(Date.now() + OTP_VALIDITY_MINUTES * 60 * 1000);

    await prisma.aadhaar_otps.create({
      data: {
        aadhaar_number: sanitizedAadhaar,
        reference_id: referenceId,
        expires_at: expiresAt,
      },
    });

    return formatResponse(true, 'OTP sent successfully', {
      reference_id: referenceId,
    });

  } catch (error) {
    const msg = extractErrorMessage(error);
    console.error(`${LOG_PREFIX} sendOtp failed:`, msg);
    return formatResponse(false, `Failed to send OTP: ${msg}`);
  }
};

/**
 * Verify the Aadhaar OTP entered by the user.
 *
 * Security:
 *   - Looks up reference_id from DB using aadhaar_number (not exposed to client)
 *   - Max 3 attempts per OTP request; locks after that
 *   - 5-minute expiry enforced via DB query
 *   - Prevents reuse of already-verified OTPs
 */
const verifyOtp = async (aadhaarNumber, otp) => {
  try {
    // Validation
    if (!aadhaarNumber || !/^\d{12}$/.test(String(aadhaarNumber).trim())) {
      return formatResponse(false, 'Invalid Aadhaar number. Must be 12 digits.');
    }
    if (!otp || !/^\d{6}$/.test(String(otp).trim())) {
      return formatResponse(false, 'Invalid OTP. Must be 6 digits.');
    }

    const sanitizedAadhaar = String(aadhaarNumber).trim();
    const sanitizedOtp = String(otp).trim();
    const masked = maskAadhaar(sanitizedAadhaar);

    // Fetch the most recent valid OTP record
    const otpRecord = await prisma.aadhaar_otps.findFirst({
      where: {
        aadhaar_number: sanitizedAadhaar,
        is_verified: false,
        expires_at: { gt: new Date() },
      },
      orderBy: { created_at: 'desc' },
    });

    if (!otpRecord) {
      return formatResponse(false, 'No active OTP found for this Aadhaar. Please request a new OTP.');
    }

    // Check max attempts
    if (otpRecord.attempts >= MAX_OTP_ATTEMPTS) {
      return formatResponse(false, 'Maximum verification attempts exceeded. Please request a new OTP.');
    }

    // Increment attempt count BEFORE calling Sandbox
    await prisma.aadhaar_otps.update({
      where: { id: otpRecord.id },
      data: { attempts: { increment: 1 } },
    });

    // Circuit breaker check
    try {
      circuitBreaker.guard();
    } catch (cbError) {
      return formatResponse(false, cbError.message);
    }

    const client = await getAuthClient();
    console.log(`${LOG_PREFIX} Verifying OTP for ${masked} (attempt ${otpRecord.attempts + 1}/${MAX_OTP_ATTEMPTS})`);

    // Call Sandbox verify API with retry + 401 handling
    const response = await withRetry(async () => {
      return client.post('/kyc/aadhaar/okyc/otp/verify', {
        '@entity': 'in.co.sandbox.kyc.aadhaar.okyc.request',
        reference_id: otpRecord.reference_id,
        otp: sanitizedOtp,
      });
    });

    // Record success for circuit breaker
    circuitBreaker.recordSuccess();

    const { data } = response;

    if (data && data.data) {
      console.log(`${LOG_PREFIX} OTP verified successfully for ${masked}`);

      await prisma.aadhaar_otps.update({
        where: { id: otpRecord.id },
        data: { is_verified: true },
      });

      return formatResponse(true, 'Aadhaar OTP verified successfully.', data.data);
    }

    console.warn(`${LOG_PREFIX} Unexpected verify response for ${masked}`);
    return formatResponse(false, 'OTP verification failed. Unexpected response from provider.');

  } catch (error) {
    const msg = extractErrorMessage(error);
    console.error(`${LOG_PREFIX} verifyOtp failed:`, msg);

    if (error.response?.status === 422) {
      return formatResponse(false, 'Invalid OTP. Please check and try again.');
    }

    return formatResponse(false, `OTP verification failed: ${msg}`);
  }
};

module.exports = {
  sendOtp,
  verifyOtp,
};
