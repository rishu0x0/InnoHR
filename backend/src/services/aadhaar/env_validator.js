/**
 * Aadhaar Environment Variable Validator
 *
 * Validates that all required Sandbox KYC credentials are properly configured
 * before the server attempts to initialize the token manager.
 *
 * In production mode (NODE_ENV=production):
 *   - Placeholder values cause a FATAL error (server won't start)
 *   - Missing values cause a FATAL error
 *
 * In development mode:
 *   - Placeholder values cause a WARNING (server starts but OTP features disabled)
 *   - Missing values cause a WARNING
 *
 * Usage:
 *   const { validateAadhaarEnv } = require('./env_validator');
 *   validateAadhaarEnv(); // call before initializeTokenManager()
 */

const LOG_PREFIX = '[AadhaarEnvValidator]';

const PLACEHOLDER_PATTERNS = [
  'your_sandbox',
  'placeholder',
  'xxx',
  'changeme',
  'replace_me',
  'todo',
];

/**
 * Check if a value looks like a placeholder.
 */
const isPlaceholder = (value) => {
  if (!value) return false;
  const lower = value.toLowerCase();
  return PLACEHOLDER_PATTERNS.some((p) => lower.includes(p));
};

/**
 * Validate Aadhaar-related environment variables.
 *
 * @returns {{ valid: boolean, warnings: string[] }}
 */
const validateAadhaarEnv = () => {
  const isProduction = process.env.NODE_ENV === 'production';
  const warnings = [];
  const errors = [];

  // Required variables
  const required = [
    { key: 'SANDBOX_API_KEY', label: 'Sandbox API Key' },
    { key: 'SANDBOX_API_SECRET', label: 'Sandbox API Secret' },
  ];

  for (const { key, label } of required) {
    const value = process.env[key];

    if (!value || value.trim() === '') {
      errors.push(`${label} (${key}) is missing`);
    } else if (isPlaceholder(value)) {
      errors.push(`${label} (${key}) contains a placeholder value: "${value}"`);
    }
  }

  // Validate SANDBOX_BASE_URL format
  const baseUrl = process.env.SANDBOX_BASE_URL;
  if (baseUrl) {
    try {
      const url = new URL(baseUrl);
      if (isProduction && url.protocol !== 'https:') {
        warnings.push(`SANDBOX_BASE_URL should use HTTPS in production (current: ${url.protocol})`);
      }
    } catch {
      errors.push(`SANDBOX_BASE_URL is not a valid URL: "${baseUrl}"`);
    }
  }

  // Report results
  if (errors.length > 0) {
    const message = `${LOG_PREFIX} Configuration issues:\n  - ${errors.join('\n  - ')}`;

    if (isProduction) {
      console.error(`\n${'═'.repeat(70)}`);
      console.error(`FATAL: ${message}`);
      console.error(`Aadhaar OTP will NOT function. Fix .env and restart.`);
      console.error(`${'═'.repeat(70)}\n`);
      throw new Error(`${LOG_PREFIX} Invalid production configuration. See logs above.`);
    } else {
      console.warn(`\n${'─'.repeat(70)}`);
      console.warn(`WARNING: ${message}`);
      console.warn(`Aadhaar OTP features will be unavailable until credentials are set.`);
      console.warn(`${'─'.repeat(70)}\n`);
    }
  }

  for (const w of warnings) {
    console.warn(`${LOG_PREFIX} ${w}`);
  }

  if (errors.length === 0 && warnings.length === 0) {
    console.log(`${LOG_PREFIX} All environment variables validated successfully.`);
  }

  return { valid: errors.length === 0, warnings };
};

module.exports = { validateAadhaarEnv };
