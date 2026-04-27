# Aadhaar OTP — Production Deployment Checklist

## Pre-Deployment

- [ ] Replace placeholder Sandbox credentials in `.env`:
  - `SANDBOX_API_KEY` — your real production API key
  - `SANDBOX_API_SECRET` — your real production API secret
  - `SANDBOX_BASE_URL` — must be `https://api.sandbox.co.in`

- [ ] Set `NODE_ENV=production` in environment

- [ ] Run Prisma migration on production database:
  ```bash
  npx prisma migrate deploy
  ```

- [ ] Verify HTTPS/TLS termination is configured (reverse proxy or load balancer)

- [ ] Confirm Sandbox IP whitelisting (if Sandbox requires it for production keys)

## Security Verification

- [ ] Test OTP resend is blocked within 60 seconds (per-Aadhaar cooldown)
- [ ] Test daily cap: 6th OTP request for same Aadhaar returns error
- [ ] Test max 3 verify attempts on same OTP session returns 429
- [ ] Test circuit breaker: after 3 Sandbox failures, subsequent calls fail-fast
- [ ] Verify no full Aadhaar number appears in any log output
- [ ] Verify `reference_id` is not exposed in API responses

## Infrastructure

- [ ] Configure log rotation (PM2 / systemd / cloud logging)
- [ ] Set up monitoring for:
  - Token refresh failure alerts (3+ consecutive failures)
  - Circuit breaker state changes (OPEN events)
  - Daily OTP volume per Aadhaar (abuse detection)
- [ ] Configure process manager (PM2, systemd) with auto-restart
- [ ] Set appropriate memory limits for the Node.js process

## Post-Deployment

- [ ] Smoke test: `POST /auth/send-aadhaar-otp` with a valid test Aadhaar
- [ ] Verify token auto-refresh fires after 23 hours
- [ ] Monitor error rates for first 24 hours
