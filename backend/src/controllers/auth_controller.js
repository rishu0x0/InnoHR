const authService = require('../services/auth_service');
const aadhaarService = require('../services/aadhaar/aadhaar_service');
const { sendSuccess, sendError, sendValidationError } = require('../utils/response');
const prisma = require('../config/db');
const crypto = require('crypto');

/**
 * Register a new worker
 * POST /auth/register
 */
const register = async (req, res) => {
  try {
    const { full_name, email, country_code, mobile_number, password, role, aadhar_number } = req.body;

    const errors = {};
    if (!country_code) errors.country_code = 'Country code is required';
    if (!mobile_number) errors.mobile_number = 'Mobile number is required';
    if (!password) {
      errors.password = 'Password is required';
    } else if (password.length < 6) {
      errors.password = 'Password must be at least 6 characters long';
    }
    if (!aadhar_number || !/^\d{12}$/.test(aadhar_number)) {
      errors.aadhar_number = 'Aadhaar number must be exactly 12 digits';
    }
    if (email && !/^\S+@\S+\.\S+$/.test(email)) {
      errors.email = 'Invalid email format';
    }

    if (Object.keys(errors).length > 0) {
      return sendValidationError(res, errors);
    }

    const sanitizedAadhaar = String(aadhar_number).trim();

    const verifiedAadhaar = await prisma.aadhaar_otps.findFirst({
      where: { aadhaar_number: sanitizedAadhaar, is_verified: true },
      orderBy: { created_at: 'desc' },
    });

    if (!verifiedAadhaar) {
      return sendError(res, 'Aadhaar not verified. Please complete Aadhaar OTP verification first.', 403);
    }

    const files = req.files || {};
    if (!files['aadhar_card'] || !files['passbook']) {
      return sendError(res, 'Aadhaar and Passbook PDFs are strictly required.', 400);
    }

    const aadharFile = files['aadhar_card'][0];
    const passbookFile = files['passbook'][0];
    const profileImageFile = files['profile_image'] ? files['profile_image'][0] : null;

    if (aadharFile.mimetype !== 'application/pdf' || passbookFile.mimetype !== 'application/pdf') {
      return sendError(res, 'Aadhaar and Passbook must be PDF files.', 400);
    }

    if (profileImageFile && !profileImageFile.mimetype.startsWith('image/')) {
      return sendError(res, 'Profile photo must be an image.', 400);
    }

    const result = await authService.register(
      full_name, email || null, country_code, mobile_number, password, role, aadhar_number,
      { aadharFile, passbookFile, profileImageFile }
    );

    if (!result.success) {
      return sendError(res, result.message, 400);
    }

    return sendSuccess(res, { user: result.user }, result.message);
  } catch (error) {
    console.error('Error in register controller:', error);
    return sendError(res, 'Internal server error', 500);
  }
};

/**
 * Register a Government Official (SE/EE/DEE/AE)
 * POST /auth/register-official
 */
const registerOfficial = async (req, res) => {
  try {
    const { full_name, designation, office, country_code, mobile_number, password } = req.body;

    const errors = {};
    if (!full_name || full_name.trim().length < 2) errors.full_name = 'Name is required (min 2 characters)';
    if (!designation) errors.designation = 'Designation is required';
    if (!country_code) errors.country_code = 'Country code is required';
    if (!mobile_number) errors.mobile_number = 'Mobile number is required';
    if (!password) {
      errors.password = 'Password is required';
    } else if (password.length < 6) {
      errors.password = 'Password must be at least 6 characters long';
    }

    if (Object.keys(errors).length > 0) {
      return sendValidationError(res, errors);
    }

    const result = await authService.registerOfficial({
      fullName: full_name, designation, office, countryCode: country_code, mobileNumber: mobile_number, password,
    });

    if (!result.success) {
      return sendError(res, result.message, 400);
    }

    return sendSuccess(res, {
      token: result.token, refreshToken: result.refreshToken, user: result.user,
    }, result.message);
  } catch (error) {
    console.error('Error in registerOfficial controller:', error);
    return sendError(res, 'Internal server error', 500);
  }
};

/**
 * Login with mobile number and password.
 * Government officials receive an OTP challenge instead of tokens.
 * Non-gov users: device_id and android_id enable single-device login enforcement.
 * POST /auth/login
 */
const login = async (req, res) => {
  try {
    const { mobile_number, password, country_code, device_id, android_id } = req.body;

    const errors = {};
    if (!mobile_number) errors.mobile_number = 'Mobile number is required';
    if (!password) errors.password = 'Password is required';

    if (Object.keys(errors).length > 0) {
      return sendValidationError(res, errors);
    }

    const result = await authService.login(mobile_number, password, country_code, device_id, android_id);

    if (!result.success) {
      if (result.device_conflict) {
        return res.status(409).json({
          success: false,
          message: result.message,
          error_code: 'DEVICE_CONFLICT',
        });
      }
      return sendError(res, result.message, 401);
    }

    if (result.requires_otp) {
      return sendSuccess(res, {
        requires_otp: true,
        country_code: result.country_code,
        mobile_number: result.mobile_number,
      }, result.message);
    }

    return sendSuccess(res, {
      token: result.token, refreshToken: result.refreshToken, user: result.user,
    }, result.message);
  } catch (error) {
    console.error('Error in login controller:', error);
    return sendError(res, 'Internal server error', 500);
  }
};

/**
 * Force login: deactivate all other devices and log in from the new device.
 * POST /auth/force-login
 */
const forceLogin = async (req, res) => {
  try {
    const { mobile_number, password, country_code, device_id, android_id } = req.body;

    const errors = {};
    if (!mobile_number) errors.mobile_number = 'Mobile number is required';
    if (!password) errors.password = 'Password is required';
    if (!device_id) errors.device_id = 'Device ID is required';

    if (Object.keys(errors).length > 0) {
      return sendValidationError(res, errors);
    }

    const result = await authService.forceLogin(mobile_number, password, country_code, device_id, android_id);

    if (!result.success) {
      return sendError(res, result.message, 401);
    }

    return sendSuccess(res, {
      token: result.token, refreshToken: result.refreshToken, user: result.user,
    }, result.message);
  } catch (error) {
    console.error('Error in forceLogin controller:', error);
    return sendError(res, 'Internal server error', 500);
  }
};

/**
 * Issue login tokens for government officials after client-side MSG91 OTP verification.
 * POST /auth/verify-login-otp
 */
const verifyLoginOtp = async (req, res) => {
  try {
    const { country_code, mobile_number } = req.body;

    if (!country_code || !mobile_number) {
      return sendError(res, 'Country code and mobile number are required', 400);
    }

    const result = await authService.verifyLoginOtp(country_code, mobile_number);

    if (!result.success) {
      return sendError(res, result.message, 401);
    }

    return sendSuccess(res, {
      token: result.token, refreshToken: result.refreshToken, user: result.user,
    }, result.message);
  } catch (error) {
    console.error('Error in verifyLoginOtp controller:', error);
    return sendError(res, 'Internal server error', 500);
  }
};

/**
 * Send OTP to mobile for forgot password flow.
 * POST /auth/forgot-password
 */
const forgotPassword = async (req, res) => {
  try {
    const { country_code, mobile_number } = req.body;

    if (!mobile_number) {
      return sendError(res, 'Mobile number is required', 400);
    }

    const mobileRegex = /^\d{10,15}$/;
    if (!mobileRegex.test(mobile_number)) {
      return sendError(res, 'Invalid mobile number format', 400);
    }

    const result = await authService.sendForgotPasswordOtp(country_code || '+91', mobile_number);

    if (!result.success) {
      return sendError(res, result.message, 400);
    }

    return sendSuccess(res, null, result.message);
  } catch (error) {
    console.error('Error in forgotPassword controller:', error);
    return sendError(res, 'Internal server error', 500);
  }
};

/**
 * Reset password using OTP.
 * POST /auth/reset-password
 */
const resetPassword = async (req, res) => {
  try {
    const { country_code, mobile_number, otp, new_password } = req.body;

    const errors = {};
    if (!country_code) errors.country_code = 'Country code is required';
    if (!mobile_number) errors.mobile_number = 'Mobile number is required';
    if (!otp || !/^\d{6}$/.test(String(otp).trim())) errors.otp = 'OTP must be exactly 6 digits';
    if (!new_password) {
      errors.new_password = 'New password is required';
    } else if (new_password.length < 6) {
      errors.new_password = 'Password must be at least 6 characters';
    }

    if (Object.keys(errors).length > 0) {
      return sendValidationError(res, errors);
    }

    const result = await authService.resetPassword(country_code, mobile_number, String(otp).trim(), new_password);

    if (!result.success) {
      return sendError(res, result.message, 400);
    }

    return sendSuccess(res, null, result.message);
  } catch (error) {
    console.error('Error in resetPassword controller:', error);
    return sendError(res, 'Internal server error', 500);
  }
};

/**
 * Change password for the authenticated user.
 * POST /auth/change-password  (requires auth)
 */
const changePassword = async (req, res) => {
  try {
    const { current_password, new_password } = req.body;

    const errors = {};
    if (!current_password) errors.current_password = 'Current password is required';
    if (!new_password) {
      errors.new_password = 'New password is required';
    } else if (new_password.length < 6) {
      errors.new_password = 'New password must be at least 6 characters';
    }

    if (Object.keys(errors).length > 0) {
      return sendValidationError(res, errors);
    }

    const userId = req.user.id;
    const result = await authService.changePassword(userId, current_password, new_password);

    if (!result.success) {
      return sendError(res, result.message, 400);
    }

    return sendSuccess(res, null, result.message);
  } catch (error) {
    console.error('Error in changePassword controller:', error);
    return sendError(res, 'Internal server error', 500);
  }
};

/**
 * Send OTP to mobile number (for Government Official registration)
 * POST /auth/send-mobile-otp
 */
const sendMobileOtp = async (req, res) => {
  try {
    const { country_code, mobile_number } = req.body;

    if (!country_code || !mobile_number) {
      return sendError(res, 'Country code and mobile number are required', 400);
    }

    const mobileRegex = /^\d{10,15}$/;
    if (!mobileRegex.test(mobile_number)) {
      return sendError(res, 'Invalid mobile number format', 400);
    }

    const existingUser = await prisma.users.findUnique({
      where: { country_code_mobile_number: { country_code, mobile_number } },
    });

    if (existingUser) {
      return sendError(res, 'Mobile number is already registered', 400);
    }

    const otp = crypto.randomInt(100000, 999999).toString();
    const expiresAt = new Date(Date.now() + 5 * 60 * 1000);

    await prisma.mobile_otps.create({
      data: { country_code, mobile: mobile_number, otp, expires_at: expiresAt },
    });

    console.log(`\n===================================`);
    console.log(`[MOBILE OTP] ${country_code}${mobile_number} => ${otp}`);
    console.log(`===================================\n`);

    return sendSuccess(res, null, 'OTP sent successfully to mobile number');
  } catch (error) {
    console.error('Error in sendMobileOtp:', error);
    return sendError(res, 'Internal server error', 500);
  }
};

/**
 * Verify mobile OTP (for Government Official registration)
 * POST /auth/verify-mobile-otp
 */
const verifyMobileOtp = async (req, res) => {
  try {
    const { country_code, mobile_number, otp } = req.body;

    if (!country_code || !mobile_number || !otp) {
      return sendError(res, 'Country code, mobile number, and OTP are required', 400);
    }

    const record = await prisma.mobile_otps.findFirst({
      where: {
        country_code,
        mobile: mobile_number,
        otp,
        is_used: false,
        expires_at: { gt: new Date() },
      },
      orderBy: { created_at: 'desc' },
    });

    if (!record) {
      return sendError(res, 'Invalid or expired OTP', 400);
    }

    await prisma.mobile_otps.update({ where: { id: record.id }, data: { is_used: true } });

    return sendSuccess(res, null, 'Mobile number verified successfully');
  } catch (error) {
    console.error('Error in verifyMobileOtp:', error);
    return sendError(res, 'Internal server error', 500);
  }
};

/**
 * Send Aadhaar OTP (for Worker registration)
 * POST /auth/send-aadhaar-otp
 */
const sendAadhaarOtp = async (req, res) => {
  try {
    const { aadhaar_number } = req.body;

    if (!aadhaar_number || !/^\d{12}$/.test(String(aadhaar_number).trim())) {
      return sendValidationError(res, { aadhaar_number: 'Aadhaar number must be exactly 12 digits' });
    }

    const sanitizedAadhaar = String(aadhaar_number).trim();

    const existingUser = await prisma.users.findFirst({
      where: { aadhar_number: sanitizedAadhaar },
      select: { id: true },
    });

    if (existingUser) {
      return sendError(res, 'Aadhaar already registered', 409);
    }

    const result = await aadhaarService.sendOtp(sanitizedAadhaar);

    if (!result.success) {
      return sendError(res, result.message, 400);
    }

    return sendSuccess(res, null, 'OTP sent successfully');
  } catch (error) {
    console.error('Error in sendAadhaarOtp:', error);
    return sendError(res, 'Internal server error', 500);
  }
};

/**
 * Verify Aadhaar OTP (for Worker registration)
 * POST /auth/verify-aadhaar-otp
 */
const verifyAadhaarOtp = async (req, res) => {
  try {
    const { aadhaar_number, otp } = req.body;

    const errors = {};
    if (!aadhaar_number || !/^\d{12}$/.test(String(aadhaar_number).trim())) {
      errors.aadhaar_number = 'Aadhaar number must be exactly 12 digits';
    }
    if (!otp || !/^\d{6}$/.test(String(otp).trim())) {
      errors.otp = 'OTP must be exactly 6 digits';
    }

    if (Object.keys(errors).length > 0) {
      return sendValidationError(res, errors);
    }

    const result = await aadhaarService.verifyOtp(
      String(aadhaar_number).trim(),
      String(otp).trim()
    );

    if (!result.success) {
      const status = result.message.includes('Maximum verification attempts') ? 429
        : result.message.includes('No active OTP') ? 404
        : 400;
      return sendError(res, result.message, status);
    }

    return sendSuccess(res, { aadhaar_verified: true }, 'Aadhaar verified successfully');
  } catch (error) {
    console.error('Error in verifyAadhaarOtp:', error);
    return sendError(res, 'Internal server error', 500);
  }
};

/**
 * Admin: Update any user's password by mobile number.
 * POST /auth/admin/update-user-password (requires admin role)
 */
const adminUpdateUserPassword = async (req, res) => {
  try {
    const { mobile_number, new_password } = req.body;

    const errors = {};
    if (!mobile_number) errors.mobile_number = 'Mobile number is required';
    if (!new_password) {
      errors.new_password = 'New password is required';
    } else if (new_password.length < 6) {
      errors.new_password = 'Password must be at least 6 characters long';
    }

    if (Object.keys(errors).length > 0) {
      return sendValidationError(res, errors);
    }

    const result = await authService.adminUpdateUserPassword(mobile_number, new_password);

    if (!result.success) {
      return sendError(res, result.message, 400);
    }

    return sendSuccess(res, { user: result.user }, result.message);
  } catch (error) {
    console.error('Error in adminUpdateUserPassword:', error);
    return sendError(res, 'Internal server error', 500);
  }
};

/**
 * Admin: Update any user's details (name, email, mobile number) by mobile number.
 * POST /auth/admin/update-user-details (requires admin role)
 */
const adminUpdateUserDetails = async (req, res) => {
  try {
    const { mobile_number, full_name, email, updated_mobile_number } = req.body;

    if (!mobile_number) {
      return sendValidationError(res, { mobile_number: 'Current mobile number is required to identify the user' });
    }

    // Check if at least one field is being updated
    if (!full_name && !email && !updated_mobile_number) {
      return sendError(res, 'At least one field (full_name, email, or updated_mobile_number) must be provided', 400);
    }

    const updateData = {};
    if (full_name !== undefined) updateData.full_name = full_name;
    if (email !== undefined) updateData.email = email;
    if (updated_mobile_number !== undefined) updateData.mobile_number = updated_mobile_number;

    const result = await authService.adminUpdateUserDetails(mobile_number, updateData);

    if (!result.success) {
      return sendError(res, result.message, 400);
    }

    return sendSuccess(res, { user: result.user }, result.message);
  } catch (error) {
    console.error('Error in adminUpdateUserDetails:', error);
    return sendError(res, 'Internal server error', 500);
  }
};

module.exports = {
  register,
  registerOfficial,
  login,
  forceLogin,
  verifyLoginOtp,
  forgotPassword,
  resetPassword,
  changePassword,
  sendMobileOtp,
  verifyMobileOtp,
  sendAadhaarOtp,
  verifyAadhaarOtp,
  adminUpdateUserPassword,
  adminUpdateUserDetails,
};
