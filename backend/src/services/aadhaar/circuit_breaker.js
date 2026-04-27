/**
 * Circuit Breaker for Sandbox KYC API
 *
 * Prevents cascading failures when Sandbox is down by short-circuiting
 * requests instead of waiting for timeout × retries on every call.
 *
 * States:
 *   CLOSED     → Normal operation, requests pass through
 *   OPEN       → Sandbox is down, immediately reject for OPEN_DURATION_MS
 *   HALF_OPEN  → Cooldown expired, allow 1 probe request to test recovery
 *
 * Usage:
 *   const breaker = require('./circuit_breaker');
 *   breaker.guard();                  // throws if circuit is OPEN
 *   breaker.recordSuccess();          // on successful Sandbox call
 *   breaker.recordFailure();          // on failed Sandbox call
 */

const LOG_PREFIX = '[CircuitBreaker]';

// ──── Configuration ────────────────────────────────────────────────────────────

const FAILURE_THRESHOLD = 3;           // consecutive failures to trip
const OPEN_DURATION_MS = 60 * 1000;    // stay OPEN for 60 seconds

// ──── State ────────────────────────────────────────────────────────────────────

const STATE = { CLOSED: 'CLOSED', OPEN: 'OPEN', HALF_OPEN: 'HALF_OPEN' };

let state = STATE.CLOSED;
let failureCount = 0;
let lastFailureAt = 0;
let nextAttemptAt = 0;                 // when HALF_OPEN probe is allowed

// ──── Public API ───────────────────────────────────────────────────────────────

/**
 * Call before every Sandbox request.
 * Throws a descriptive error if the circuit is OPEN (service unavailable).
 * Transitions from OPEN → HALF_OPEN when cooldown expires.
 */
const guard = () => {
  if (state === STATE.CLOSED) return;

  if (state === STATE.OPEN) {
    if (Date.now() >= nextAttemptAt) {
      // Cooldown expired → allow one probe
      state = STATE.HALF_OPEN;
      console.log(`${LOG_PREFIX} Transitioning OPEN → HALF_OPEN (allowing probe request)`);
      return;
    }

    const waitSec = Math.ceil((nextAttemptAt - Date.now()) / 1000);
    throw new Error(
      `Aadhaar verification service is temporarily unavailable. Please try again in ${waitSec} seconds.`
    );
  }

  // HALF_OPEN: allow the probe request through
};

/**
 * Call after a successful Sandbox response.
 */
const recordSuccess = () => {
  if (state !== STATE.CLOSED) {
    console.log(`${LOG_PREFIX} Probe succeeded. Circuit CLOSED.`);
  }
  state = STATE.CLOSED;
  failureCount = 0;
};

/**
 * Call after a failed Sandbox response (5xx / network error).
 * Does NOT count 4xx client errors (bad Aadhaar, wrong OTP) as failures.
 */
const recordFailure = () => {
  failureCount++;
  lastFailureAt = Date.now();

  if (state === STATE.HALF_OPEN) {
    // Probe failed → back to OPEN
    state = STATE.OPEN;
    nextAttemptAt = Date.now() + OPEN_DURATION_MS;
    console.error(`${LOG_PREFIX} Probe failed. Circuit re-OPENED for ${OPEN_DURATION_MS / 1000}s`);
    return;
  }

  if (failureCount >= FAILURE_THRESHOLD) {
    state = STATE.OPEN;
    nextAttemptAt = Date.now() + OPEN_DURATION_MS;
    console.error(`${LOG_PREFIX} ${failureCount} consecutive failures. Circuit OPENED for ${OPEN_DURATION_MS / 1000}s`);
  }
};

/**
 * Get current circuit breaker status (for health-check endpoints).
 */
const getStatus = () => ({
  state,
  failureCount,
  lastFailureAt: lastFailureAt ? new Date(lastFailureAt).toISOString() : null,
  nextAttemptAt: state === STATE.OPEN ? new Date(nextAttemptAt).toISOString() : null,
});

module.exports = {
  guard,
  recordSuccess,
  recordFailure,
  getStatus,
};
