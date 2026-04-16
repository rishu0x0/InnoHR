const express = require('express');
const router = express.Router();
const rateLimit = require('express-rate-limit');
const authController = require('../controllers/auth_controller');
const { authMiddleware } = require('../middlewares/auth_middleware');
const { uploadRegistrationDocs, handleUploadError } = require('../middlewares/upload_middleware');

const otpLimiter = rateLimit({
  windowMs: 10 * 60 * 1000, // 10 minutes
  max: 3, // Limit each IP to 3 requests per 10 minutes
  message: { success: false, message: 'Too many OTP requests from this IP, please try again after 10 minutes' }
});

/**
 * @route   POST /auth/register
 * @desc    Register a new user (for admin)
 * @access  Public
 * @body    { full_name?: string, email: string, country_code: string, mobile_number: string, password: string, role?: string, aadhar_number: string }
 */
router.post('/register', uploadRegistrationDocs, handleUploadError, authController.register);

/**
 * @route   POST /auth/send-otp
 * @desc    Send OTP to email
 * @access  Public
 */
router.post('/send-otp', otpLimiter, authController.sendOtp);

/**
 * @route   POST /auth/verify-otp
 * @desc    Verify OTP
 * @access  Public
 */
router.post('/verify-otp', authController.verifyOtp);

/**
 * @route   POST /auth/login
 * @desc    Login with mobile number and password
 * @access  Public
 * @body    { mobile_number: string, password: string, country_code?: string }
 */
router.post('/login', authController.login);

/**
 * @route   GET /auth/me
 * @desc    Get current authenticated user
 * @access  Private
 */
router.get('/me', authMiddleware, (req, res) => {
  const { sendSuccess } = require('../utils/response');
  return sendSuccess(res, { user: req.user }, 'User retrieved successfully');
});

/**
 * @route   POST /auth/refresh
 * @desc    Exchange a valid refresh token for new access + refresh tokens
 * @access  Public
 * @body    { refreshToken: string }
 */
router.post('/refresh', async (req, res) => {
  const { sendSuccess, sendError } = require('../utils/response');
  const { verifyRefreshToken, generateToken, generateRefreshToken } = require('../config/jwt');
  const prisma = require('../config/db');

  try {
    const { refreshToken } = req.body;

    if (!refreshToken) {
      return sendError(res, 'Refresh token is required', 400);
    }

    // Verify the refresh token
    let decoded;
    try {
      decoded = verifyRefreshToken(refreshToken);
    } catch (error) {
      return sendError(res, 'Invalid or expired refresh token', 401);
    }

    // Fetch user from DB to ensure they still exist and get latest role
    const user = await prisma.users.findUnique({
      where: { id: decoded.id },
      select: {
        id: true,
        mobile_number: true,
        country_code: true,
        full_name: true,
        role: true,
        is_mobile_verified: true,
        profile_image_url: true,
        created_at: true,
        last_login_at: true,
      },
    });

    if (!user) {
      return sendError(res, 'User not found', 401);
    }

    // Generate new token pair
    const tokenPayload = {
      id: user.id,
      mobile_number: user.mobile_number,
      country_code: user.country_code,
      role: user.role,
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
