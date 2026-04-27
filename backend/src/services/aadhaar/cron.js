/**
 * Aadhaar Token Refresh Cron
 *
 * Schedules proactive token refresh every 23 hours so the cached token
 * never expires mid-request (Sandbox tokens last 24 hours).
 *
 * Usage:
 *   const { startAadhaarCron, stopAadhaarCron } = require('./cron');
 *   startAadhaarCron();   // call once at server startup
 *   stopAadhaarCron();    // call on graceful shutdown (optional)
 */

const cron = require('node-cron');
const { refreshToken } = require('./token_manager');

const LOG_PREFIX = '[AadhaarCron]';

// ──── Cron Expression ──────────────────────────────────────────────────────────
//
// node-cron doesn't support "every 23 hours" directly.
// We use a minutely tick and track elapsed time ourselves.
//
// Alternative: Use `setInterval` for exact 23h intervals (simpler, equally reliable).
// We go with setInterval here for precision and simplicity.

const REFRESH_INTERVAL_MS = 23 * 60 * 60 * 1000; // 23 hours in ms

let intervalHandle = null;

// ──── Public API ───────────────────────────────────────────────────────────────

/**
 * Start the automatic token refresh scheduler.
 * Safe to call multiple times — subsequent calls are no-ops.
 */
const startAadhaarCron = () => {
  if (intervalHandle) {
    console.warn(`${LOG_PREFIX} Cron already running. Skipping duplicate start.`);
    return;
  }

  intervalHandle = setInterval(async () => {
    console.log(`${LOG_PREFIX} Running scheduled token refresh...`);
    const success = await refreshToken();

    if (success) {
      console.log(`${LOG_PREFIX} Scheduled refresh completed successfully.`);
    } else {
      console.error(`${LOG_PREFIX} Scheduled refresh failed. Will retry on next tick.`);
    }
  }, REFRESH_INTERVAL_MS);

  // Don't let this interval keep the process alive on shutdown
  if (intervalHandle.unref) {
    intervalHandle.unref();
  }

  console.log(`${LOG_PREFIX} Scheduled token refresh every 23 hours.`);
};

/**
 * Stop the automatic token refresh scheduler.
 * Call during graceful shutdown if needed.
 */
const stopAadhaarCron = () => {
  if (intervalHandle) {
    clearInterval(intervalHandle);
    intervalHandle = null;
    console.log(`${LOG_PREFIX} Token refresh scheduler stopped.`);
  }
};

module.exports = {
  startAadhaarCron,
  stopAadhaarCron,
};
