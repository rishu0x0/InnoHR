/**
 * Sandbox KYC Token Manager — Singleton
 *
 * Responsibilities:
 *   - Authenticate with Sandbox API and cache the access_token in memory
 *   - Automatically refresh before the 24h expiry (cron calls refreshToken)
 *   - Mutex-based deduplication: concurrent getToken() calls share one inflight request
 *   - Fail-fast if required env vars are missing
 *
 * Usage:
 *   const { initializeTokenManager, getToken } = require('./token_manager');
 *   await initializeTokenManager();          // call once at startup
 *   const token = await getToken();           // safe to call from anywhere
 */

const axios = require('axios');

// ──── Configuration ────────────────────────────────────────────────────────────

const SANDBOX_BASE_URL = process.env.SANDBOX_BASE_URL || 'https://api.sandbox.co.in';
const SANDBOX_API_KEY = process.env.SANDBOX_API_KEY;
const SANDBOX_API_SECRET = process.env.SANDBOX_API_SECRET;

const TOKEN_TTL_MS = 24 * 60 * 60 * 1000; // 24 hours in ms
const TOKEN_BUFFER_MS = 60 * 60 * 1000;   // 1 hour safety buffer

const LOG_PREFIX = '[AadhaarTokenManager]';

// ──── Singleton State ──────────────────────────────────────────────────────────

let cachedToken = null;
let tokenExpiresAt = 0;          // epoch ms
let inflightPromise = null;      // mutex: only one auth request at a time
let isInitialized = false;
let consecutiveFailures = 0;     // track refresh failures for alerting

// ──── Helpers ──────────────────────────────────────────────────────────────────

/**
 * Validate that required env vars exist.
 * Throws if missing so the server fails fast on misconfiguration.
 */
const validateConfig = () => {
  const missing = [];
  if (!SANDBOX_API_KEY) missing.push('SANDBOX_API_KEY');
  if (!SANDBOX_API_SECRET) missing.push('SANDBOX_API_SECRET');

  if (missing.length > 0) {
    throw new Error(
      `${LOG_PREFIX} Missing required environment variables: ${missing.join(', ')}`
    );
  }
};

/**
 * Fetch a fresh access_token from Sandbox /authenticate endpoint.
 * @returns {Promise<string>} access_token
 */
const fetchTokenFromSandbox = async () => {
  try {
    const response = await axios.post(
      `${SANDBOX_BASE_URL}/authenticate`,
      {},                              // empty body
      {
        headers: {
          'x-api-key': SANDBOX_API_KEY,
          'x-api-secret': SANDBOX_API_SECRET,
          'Content-Type': 'application/json',
        },
        timeout: 15000,               // 15s timeout
      }
    );

    const { access_token } = response.data;

    if (!access_token) {
      throw new Error('access_token not found in Sandbox response');
    }

    return access_token;
  } catch (error) {
    // Normalize axios errors into a readable message
    const message =
      error.response?.data?.message ||
      error.response?.statusText ||
      error.message;

    throw new Error(`${LOG_PREFIX} Authentication failed: ${message}`);
  }
};

// ──── Public API ───────────────────────────────────────────────────────────────

/**
 * Initialize the token manager by fetching the first token.
 * Call this ONCE during server startup.
 */
const initializeTokenManager = async () => {
  validateConfig();

  try {
    console.log(`${LOG_PREFIX} Initializing — fetching first token...`);
    const token = await fetchTokenFromSandbox();

    cachedToken = token;
    tokenExpiresAt = Date.now() + TOKEN_TTL_MS;
    isInitialized = true;

    console.log(`${LOG_PREFIX} Token fetched successfully. Expires at ${new Date(tokenExpiresAt).toISOString()}`);
  } catch (error) {
    console.error(`${LOG_PREFIX} Initial token fetch failed:`, error.message);
    console.warn(`${LOG_PREFIX} Server started WITHOUT a valid Sandbox token. First API call will retry.`);
    isInitialized = true; // allow server to start; getToken will retry
  }
};

/**
 * Get the current valid token. If expired or missing, fetches a new one.
 * Safe for concurrent callers — uses a mutex (shared inflight Promise).
 *
 * @returns {Promise<string>} access_token
 */
const getToken = async () => {
  // Fast path: token is cached and still within safe window
  if (cachedToken && Date.now() < tokenExpiresAt - TOKEN_BUFFER_MS) {
    return cachedToken;
  }

  // Slow path: need to refresh.  Deduplicate concurrent callers.
  if (inflightPromise) {
    return inflightPromise;
  }

  inflightPromise = (async () => {
    try {
      console.log(`${LOG_PREFIX} Token expired or missing — refreshing...`);
      const token = await fetchTokenFromSandbox();

      cachedToken = token;
      tokenExpiresAt = Date.now() + TOKEN_TTL_MS;

      console.log(`${LOG_PREFIX} Token refreshed successfully. New expiry: ${new Date(tokenExpiresAt).toISOString()}`);
      return token;
    } catch (error) {
      // If refresh fails but we still have a cached token (even if stale), return it
      if (cachedToken) {
        console.warn(`${LOG_PREFIX} Refresh failed, returning stale token:`, error.message);
        return cachedToken;
      }
      throw error;
    } finally {
      inflightPromise = null;
    }
  })();

  return inflightPromise;
};

/**
 * Force-refresh the token. Called by the cron job.
 * Does NOT throw — logs errors and retries on next cron tick.
 *
 * @returns {Promise<boolean>} true if refresh succeeded
 */
const refreshToken = async () => {
  try {
    console.log(`${LOG_PREFIX} Proactive refresh triggered by cron...`);
    const token = await fetchTokenFromSandbox();

    cachedToken = token;
    tokenExpiresAt = Date.now() + TOKEN_TTL_MS;
    consecutiveFailures = 0;

    console.log(`${LOG_PREFIX} Proactive refresh succeeded. New expiry: ${new Date(tokenExpiresAt).toISOString()}`);
    return true;
  } catch (error) {
    consecutiveFailures++;
    console.error(`${LOG_PREFIX} Proactive refresh failed (attempt ${consecutiveFailures}):`, error.message);

    if (consecutiveFailures >= 3) {
      console.error(`${LOG_PREFIX} ⚠️  ${consecutiveFailures} CONSECUTIVE TOKEN REFRESH FAILURES. Check Sandbox credentials and connectivity.`);
    }

    return false;
  }
};

/**
 * Force-refresh the token immediately. Called by aadhaar_service
 * when a 401 Unauthorized is received from Sandbox.
 *
 * Unlike refreshToken(), this DOES throw on failure.
 *
 * @returns {Promise<string>} fresh access_token
 */
const forceRefresh = async () => {
  // Invalidate cached token so getToken() won't return it
  cachedToken = null;
  tokenExpiresAt = 0;

  console.log(`${LOG_PREFIX} Force-refresh triggered (401 received)...`);
  const token = await fetchTokenFromSandbox();

  cachedToken = token;
  tokenExpiresAt = Date.now() + TOKEN_TTL_MS;
  consecutiveFailures = 0;

  console.log(`${LOG_PREFIX} Force-refresh succeeded. New expiry: ${new Date(tokenExpiresAt).toISOString()}`);
  return token;
};

/**
 * Get token metadata (for health-check / debugging endpoints).
 */
const getTokenStatus = () => ({
  isInitialized,
  hasToken: !!cachedToken,
  expiresAt: tokenExpiresAt ? new Date(tokenExpiresAt).toISOString() : null,
  isExpired: Date.now() >= tokenExpiresAt,
  ttlRemainingMs: Math.max(0, tokenExpiresAt - Date.now()),
});

module.exports = {
  initializeTokenManager,
  getToken,
  refreshToken,
  forceRefresh,
  getTokenStatus,
};
