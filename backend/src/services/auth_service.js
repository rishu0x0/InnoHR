const prisma = require('../config/db');
const { generateToken, generateRefreshToken } = require('../config/jwt');
const bcrypt = require('bcrypt');

const VALID_ROLES = ['worker', 'site_coordinator', 'admin'];

const normalizeRole = (role) => {
  if (!role) return 'worker';
  const sanitizedRole = String(role).trim().toLowerCase();
  return VALID_ROLES.includes(sanitizedRole) ? sanitizedRole : 'worker';
};

/**
 * Register a new user
 * @param {String} fullName - Full name
 * @param {String} email - Email address
 * @param {String} countryCode - Country code
 * @param {String} mobileNumber - Mobile number
 * @param {String} password - Plain text password
 * @param {String} role - User role
 * @param {String} aadharNumber - Aadhar number
 * @param {Object} files - Uploaded files
 * @returns {Object} { success: boolean, message: string, user?: Object }
 */
const register = async (fullName, email, countryCode, mobileNumber, password, role, aadharNumber, files = {}) => {
  try {
    // Validate inputs
    if (!email || !countryCode || !mobileNumber || !password || !aadharNumber) {
      return {
        success: false,
        message: 'Email, country code, mobile number, password, and aadhar number are required',
      };
    }

    // Validate mobile number format
    const mobileRegex = /^\d{10,15}$/;
    if (!mobileRegex.test(mobileNumber)) {
      return {
        success: false,
        message: 'Invalid mobile number format',
      };
    }

    // Validate password strength
    if (password.length < 6) {
      return {
        success: false,
        message: 'Password must be at least 6 characters long',
      };
    }

    // Check if user already exists
    const existingUser = await prisma.users.findUnique({
      where: {
        country_code_mobile_number: {
          country_code: countryCode,
          mobile_number: mobileNumber,
        },
      },
    });

    if (existingUser) {
      return {
        success: false,
        message: 'User with this mobile number already exists',
      };
    }

    const existingEmail = await prisma.users.findUnique({ where: { email } });
    if (existingEmail) {
      return {
        success: false,
        message: 'Email is already registered',
      };
    }

    // Verify OTP was validated
    const verifiedOtp = await prisma.email_otps.findFirst({
      where: { email, is_used: true },
      orderBy: { created_at: 'desc' }
    });

    if (!verifiedOtp) {
      return {
        success: false,
        message: 'Email not verified. Please verify your OTP first.',
      };
    }

    // Hash password
    const saltRounds = 10;
    const passwordHash = await bcrypt.hash(password, saltRounds);

    const { aadharFile, passbookFile, profileImageFile } = files;

    // Create user and documents transactionally
    const user = await prisma.$transaction(async (tx) => {
      const newUser = await tx.users.create({
        data: {
          email,
          email_verified: true,
          country_code: countryCode,
          mobile_number: mobileNumber,
          password_hash: passwordHash,
          full_name: fullName || null,
          role: normalizeRole(role),
          aadhar_number: aadharNumber,
          // profile_image_url is no longer set here as it's stored in user_documents
        },
      });

      const documentsData = [
        {
          user_id: newUser.id,
          document_type: 'AADHAAR_PDF',
          file_name: aadharFile.originalname,
          file_type: aadharFile.mimetype,
          file_size: aadharFile.size,
          file_data: aadharFile.buffer
        },
        {
          user_id: newUser.id,
          document_type: 'PASSBOOK_PDF',
          file_name: passbookFile.originalname,
          file_type: passbookFile.mimetype,
          file_size: passbookFile.size,
          file_data: passbookFile.buffer
        }
      ];

      if (profileImageFile) {
        documentsData.push({
          user_id: newUser.id,
          document_type: 'PASSPORT_PHOTO',
          file_name: profileImageFile.originalname,
          file_type: profileImageFile.mimetype,
          file_size: profileImageFile.size,
          file_data: profileImageFile.buffer
        });
      }

      await tx.user_documents.createMany({
        data: documentsData
      });

      return newUser;
    });

    // Remove sensitive data
    const userData = {
      id: user.id,
      email: user.email,
      mobile_number: user.mobile_number,
      country_code: user.country_code,
      full_name: user.full_name,
      role: normalizeRole(user.role),
      // is_mobile_verified: user.is_mobile_verified,
      profile_image_url: user.profile_image_url,
      created_at: user.created_at,
    };

    return {
      success: true,
      message: 'User registered successfully',
      user: userData,
    };
  } catch (error) {
    console.error('Error in register:', error);
    return {
      success: false,
      message: 'Failed to register user. Please try again.',
    };
  }
};

/**
 * Login with mobile number and password
 * @param {String} countryCode - Country code
 * @param {String} mobileNumber - Mobile number
 * @param {String} password - Plain text password
 * @returns {Object} { success: boolean, message: string, token?: string, user?: Object }
 */
const login = async (mobileNumber, password, countryCode = null) => {
  try {
    // Validate inputs
    if (!mobileNumber || !password) {
      return {
        success: false,
        message: 'Mobile number and password are required',
      };
    }

    // Find user
    let user = null;

    if (countryCode) {
      user = await prisma.users.findUnique({
        where: {
          country_code_mobile_number: {
            country_code: countryCode,
            mobile_number: mobileNumber,
          },
        },
      });
    }

    if (!user) {
      user = await prisma.users.findFirst({
        where: {
          mobile_number: mobileNumber,
        },
      });
    }

    if (!user) {
      return {
        success: false,
        message: 'Invalid mobile number or password',
      };
    }

    // Check if user has a password
    if (!user.password_hash) {
      return {
        success: false,
        message: 'Password not set. Please contact administrator.',
      };
    }

    // Verify password
    const isPasswordValid = await bcrypt.compare(password, user.password_hash);

    if (!isPasswordValid) {
      return {
        success: false,
        message: 'Invalid mobile number or password',
      };
    }

    // Update last login
    const updatedUser = await prisma.users.update({
      where: {
        id: user.id,
      },
      data: {
        last_login_at: new Date(),
      },
    });

    const effectiveRole = normalizeRole(updatedUser.role);

    // Generate JWT token
    const tokenPayload = {
      id: updatedUser.id,
      mobile_number: updatedUser.mobile_number,
      country_code: updatedUser.country_code,
      role: effectiveRole,
    };

    const token = generateToken(tokenPayload);
    const refreshToken = generateRefreshToken(tokenPayload);

    // Remove sensitive data from user object
    const userData = {
      id: updatedUser.id,
      mobile_number: updatedUser.mobile_number,
      country_code: updatedUser.country_code,
      full_name: updatedUser.full_name,
      role: effectiveRole,
      is_mobile_verified: updatedUser.is_mobile_verified,
      profile_image_url: updatedUser.profile_image_url,
      created_at: updatedUser.created_at,
      last_login_at: updatedUser.last_login_at,
    };

    return {
      success: true,
      message: 'Login successful',
      token,
      refreshToken,
      user: userData,
    };
  } catch (error) {
    console.error('Error in login:', error);
    return {
      success: false,
      message: 'Failed to login. Please try again.',
    };
  }
};

module.exports = {
  register,
  login,
};
