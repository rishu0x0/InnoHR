const express = require('express');
const router = express.Router();
const rateLimit = require('express-rate-limit');
const authController = require('../controllers/auth_controller');
const { authMiddleware } = require('../middlewares/auth_middleware');
const { requireRole } = require('../middlewares/role_middleware');
const { uploadRegistrationDocs, handleUploadError } = require('../middlewares/upload_middleware');

const otpLimiter = rateLimit({
  windowMs: 10 * 60 * 1000,
  max: 3,
  message: { success: false, message: 'Too many OTP requests from this IP, please try again after 10 minutes' }
});

const forgotPasswordLimiter = rateLimit({
  windowMs: 10 * 60 * 1000,
  max: 5,
  message: { success: false, message: 'Too many requests, please try again after 10 minutes' }
});

router.post('/register', uploadRegistrationDocs, handleUploadError, authController.register);
router.post('/register-official', authController.registerOfficial);

router.post('/send-mobile-otp', otpLimiter, authController.sendMobileOtp);
router.post('/verify-mobile-otp', authController.verifyMobileOtp);

router.post('/send-aadhaar-otp', otpLimiter, authController.sendAadhaarOtp);
router.post('/verify-aadhaar-otp', otpLimiter, authController.verifyAadhaarOtp);

router.post('/login', authController.login);

// Force login: deactivate other devices and log in from new device
router.post('/force-login', authController.forceLogin);

// Government official 2FA: verify OTP after successful password check
router.post('/verify-login-otp', authController.verifyLoginOtp);

// Forgot / reset password
router.post('/forgot-password', forgotPasswordLimiter, authController.forgotPassword);
router.post('/reset-password', authController.resetPassword);

// Change password (authenticated users only)
router.post('/change-password', authMiddleware, authController.changePassword);

router.get('/me', authMiddleware, (req, res) => {
  const { sendSuccess } = require('../utils/response');
  return sendSuccess(res, { user: req.user }, 'User retrieved successfully');
});

// Admin endpoints - protect with authMiddleware and requireRole
router.post('/admin/update-user-password', authMiddleware, requireRole('admin'), authController.adminUpdateUserPassword);
router.post('/admin/update-user-details', authMiddleware, requireRole('admin'), authController.adminUpdateUserDetails);

router.post('/refresh', async (req, res) => {
  const { sendSuccess, sendError } = require('../utils/response');
  const { verifyRefreshToken, generateToken, generateRefreshToken } = require('../config/jwt');
  const prisma = require('../config/db');

  try {
    const { refreshToken } = req.body;

    if (!refreshToken) {
      return sendError(res, 'Refresh token is required', 400);
    }

    let decoded;
    try {
      decoded = verifyRefreshToken(refreshToken);
    } catch (error) {
      return sendError(res, 'Invalid or expired refresh token', 401);
    }

    const user = await prisma.users.findUnique({
      where: { id: decoded.id },
      select: {
        id: true,
        mobile_number: true,
        country_code: true,
        full_name: true,
        role: true,
        designation: true,
        office: true,
        profile_image_url: true,
        created_at: true,
        last_login_at: true,
      },
    });

    if (!user) {
      return sendError(res, 'User not found', 401);
    }

    // For non-gov users, find active device and include device_id in token
    const { ENGINEERING_DESIGNATIONS, normalizeRole } = require('../services/auth_service');
    const effectiveRole = normalizeRole(user.role);
    const isGovOfficial = ENGINEERING_DESIGNATIONS.includes(effectiveRole);

    let deviceId = null;
    if (!isGovOfficial) {
      const activeDevice = await prisma.user_devices.findFirst({
        where: { user_id: user.id, is_active: true },
        select: { device_id: true },
      });
      deviceId = activeDevice?.device_id;
    }

    const tokenPayload = {
      id: user.id,
      mobile_number: user.mobile_number,
      country_code: user.country_code,
      role: effectiveRole,
      ...(deviceId && { device_id: deviceId }),
    };

    const newAccessToken = generateToken(tokenPayload);
    const newRefreshToken = generateRefreshToken(tokenPayload);

    return sendSuccess(res, {
      token: newAccessToken,
      refreshToken: newRefreshToken,
      user: user,
    }, 'Token refreshed successfully');
  } catch (error) {
    console.error('Error in refresh token:', error);
    return sendError(res, 'Failed to refresh token', 500);
  }
});

module.exports = router;
