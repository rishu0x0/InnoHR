const authService = require('../services/auth_service');
const { sendSuccess, sendError, sendValidationError } = require('../utils/response');
const prisma = require('../config/db');
const crypto = require('crypto');

const nodemailer = require('nodemailer');

const sendEmail = async (email, otp) => {
  try {
    const transporter = nodemailer.createTransport({
      host: process.env.SMTP_HOST || 'smtp.gmail.com',
      port: process.env.SMTP_PORT || 587,
      secure: process.env.SMTP_SECURE === 'true', // true for 465, false for other ports
      auth: {
        user: process.env.SMTP_USER,
        pass: process.env.SMTP_PASS,
      },
    });

    const mailOptions = {
      from: `info@innovagecloud.com`,
      to: email,
      subject: 'Your SiteTracker Verification Code',
      html: `
        <div style="font-family: Arial, sans-serif; max-width: 600px; margin: 0 auto;">
          <h2>SiteTracker Email Verification</h2>
          <p>You recently requested to register for an account. Here is your verification code:</p>
          <div style="background-color: #f4f4f4; padding: 15px; text-align: center; border-radius: 5px; margin: 20px 0;">
            <h1 style="letter-spacing: 5px; color: #333; margin: 0;">${otp}</h1>
          </div>
          <p><em>Note: This OTP is only valid for 5 minutes. Do not share it with anyone.</em></p>
        </div>
      `,
    };

    await transporter.sendMail(mailOptions);
    console.log(`[EMAIL] OTP successfully sent to ${email}`);
  } catch (error) {
    console.error(`[EMAIL ERROR] Failed to send OTP to ${email}:`, error);
    throw new Error('Failed to send email. Please ensure SMTP configuration is correct.');
  }
};

/**
 * Register a new user
 * POST /auth/register
 * Body: { full_name?: string, country_code: string, mobile_number: string, password: string, role?: string, profile_image?: file }
 */
const register = async (req, res) => {
  try {
    const { full_name, email, country_code, mobile_number, password, role, aadhar_number } = req.body;

    // Validation
    const errors = {};
    if (!email || !/^\S+@\S+\.\S+$/.test(email)) errors.email = 'Valid email is required';
    if (!country_code) errors.country_code = 'Country code is required';
    if (!mobile_number) errors.mobile_number = 'Mobile number is required';
    if (!password) {
      errors.password = 'Password is required';
    } else if (password.length < 6) {
      errors.password = 'Password must be at least 6 characters long';
    }
    if (!aadhar_number || !/^\d{12}$/.test(aadhar_number)) {
      errors.aadhar_number = 'Aadhar number must be exactly 12 digits.';
    }

    if (Object.keys(errors).length > 0) {
      return sendValidationError(res, errors);
    }

    const files = req.files || {};
    if (!files['aadhar_card'] || !files['passbook']) {
      return sendError(res, 'Aadhar and Passbook PDFs are strictly required.', 400);
    }

    const aadharFile = files['aadhar_card'][0];
    const passbookFile = files['passbook'][0];
    const profileImageFile = files['profile_image'] ? files['profile_image'][0] : null;

    if (aadharFile.mimetype !== 'application/pdf' || passbookFile.mimetype !== 'application/pdf') {
      return sendError(res, 'Aadhar and Passbook must be PDF files.', 400);
    }

    if (profileImageFile && !profileImageFile.mimetype.startsWith('image/')) {
      return sendError(res, 'Profile photo must be an image.', 400);
    }

    // Call service
    const result = await authService.register(
      full_name,
      email,
      country_code,
      mobile_number,
      password,
      role,
      aadhar_number,
      { aadharFile, passbookFile, profileImageFile }
    );

    if (!result.success) {
      return sendError(res, result.message, 400);
    }

    return sendSuccess(res, {
      user: result.user,
    }, result.message);
  } catch (error) {
    console.error('Error in register controller:', error);
    return sendError(res, 'Internal server error', 500);
  }
};

/**
 * Login with mobile number and password
 * POST /auth/login
 * Body: { mobile_number: string, password: string, country_code?: string }
 */
const login = async (req, res) => {
  try {
    const { mobile_number, password, country_code } = req.body;

    // Validation
    const errors = {};
    if (!mobile_number) errors.mobile_number = 'Mobile number is required';
    if (!password) errors.password = 'Password is required';

    if (Object.keys(errors).length > 0) {
      return sendValidationError(res, errors);
    }

    // Call service
    const result = await authService.login(mobile_number, password, country_code);

    if (!result.success) {
      return sendError(res, result.message, 401);
    }

    return sendSuccess(res, {
      token: result.token,
      refreshToken: result.refreshToken,
      user: result.user,
    }, result.message);
  } catch (error) {
    console.error('Error in login controller:', error);
    return sendError(res, 'Internal server error', 500);
  }
};

/**
 * Send OTP
 * POST /auth/send-otp
 * Body: { email: string }
 */
const sendOtp = async (req, res) => {
  try {
    const { email } = req.body;
    if (!email || !/^\S+@\S+\.\S+$/.test(email)) {
      return sendError(res, 'Invalid email address', 400);
    }

    // Check if user exists
    const existingUser = await prisma.users.findUnique({ where: { email } });
    if (existingUser) {
      return sendError(res, 'Email is already registered', 400);
    }

    // Generate 6-digit OTP
    const otp = crypto.randomInt(100000, 999999).toString();
    const expiresAt = new Date(Date.now() + 5 * 60 * 1000); // 5 mins expiry

    // Store OTP in database
    await prisma.email_otps.create({
      data: { email, otp, expires_at: expiresAt }
    });

    // Send email
    await sendEmail(email, otp);

    return sendSuccess(res, null, 'OTP sent successfully to email');
  } catch (error) {
    console.error('Error in sendOtp:', error);
    return sendError(res, 'Internal server error', 500);
  }
};

/**
 * Verify OTP
 * POST /auth/verify-otp
 * Body: { email: string, otp: string }
 */
const verifyOtp = async (req, res) => {
  try {
    const { email, otp } = req.body;
    if (!email || !otp) {
      return sendError(res, 'Email and OTP are required', 400);
    }

    const record = await prisma.email_otps.findFirst({
      where: {
        email,
        otp,
        is_used: false,
        expires_at: { gt: new Date() }
      },
      orderBy: { created_at: 'desc' }
    });

    if (!record) {
      return sendError(res, 'Invalid or expired OTP', 400);
    }

    // Mark as used
    await prisma.email_otps.update({
      where: { id: record.id },
      data: { is_used: true }
    });

    return sendSuccess(res, null, 'Email verified successfully');
  } catch (error) {
    console.error('Error in verifyOtp:', error);
    return sendError(res, 'Internal server error', 500);
  }
};

module.exports = {
  register,
  login,
  sendOtp,
  verifyOtp,
};
