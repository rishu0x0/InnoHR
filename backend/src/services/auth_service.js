const prisma = require('../config/db');
const { generateToken, generateRefreshToken } = require('../config/jwt');
const bcrypt = require('bcrypt');
const crypto = require('crypto');

const VALID_ROLES = ['worker', 'site_coordinator', 'admin', 'se', 'ee', 'dee', 'ae'];
const ENGINEERING_DESIGNATIONS = ['se', 'ee', 'dee', 'ae'];

const normalizeRole = (role) => {
  if (!role) return 'worker';
  const sanitizedRole = String(role).trim().toLowerCase();
  return VALID_ROLES.includes(sanitizedRole) ? sanitizedRole : 'worker';
};

/**
 * Register a new user (Worker flow)
 */
const register = async (fullName, email, countryCode, mobileNumber, password, role, aadharNumber, files = {}) => {
  try {
    if (!countryCode || !mobileNumber || !password || !aadharNumber) {
      return {
        success: false,
        message: 'Country code, mobile number, password, and Aadhaar number are required',
      };
    }

    const mobileRegex = /^\d{10,15}$/;
    if (!mobileRegex.test(mobileNumber)) {
      return { success: false, message: 'Invalid mobile number format' };
    }

    if (password.length < 6) {
      return { success: false, message: 'Password must be at least 6 characters long' };
    }

    const existingUser = await prisma.users.findUnique({
      where: {
        country_code_mobile_number: {
          country_code: countryCode,
          mobile_number: mobileNumber,
        },
      },
    });

    if (existingUser) {
      return { success: false, message: 'User with this mobile number already exists' };
    }

    if (email) {
      const existingEmail = await prisma.users.findUnique({ where: { email } });
      if (existingEmail) {
        return { success: false, message: 'Email is already registered' };
      }
    }

    const verifiedAadhaar = await prisma.aadhaar_otps.findFirst({
      where: {
        aadhaar_number: String(aadharNumber).trim(),
        is_verified: true,
      },
      orderBy: { created_at: 'desc' },
    });

    if (!verifiedAadhaar) {
      return {
        success: false,
        message: 'Aadhaar not verified. Please complete Aadhaar OTP verification first.',
      };
    }

    const saltRounds = 10;
    const passwordHash = await bcrypt.hash(password, saltRounds);

    const { aadharFile, passbookFile, profileImageFile } = files;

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

      await tx.user_documents.createMany({ data: documentsData });

      return newUser;
    });

    const userData = {
      id: user.id,
      email: user.email,
      mobile_number: user.mobile_number,
      country_code: user.country_code,
      full_name: user.full_name,
      role: normalizeRole(user.role),
      profile_image_url: user.profile_image_url,
      created_at: user.created_at,
    };

    return { success: true, message: 'User registered successfully', user: userData };
  } catch (error) {
    console.error('Error in register:', error);
    return { success: false, message: 'Failed to register user. Please try again.' };
  }
};

/**
 * Register a Government Official (SE/EE/DEE/AE)
 */
const registerOfficial = async ({ fullName, designation, office, countryCode, mobileNumber, password }) => {
  try {
    if (!fullName || !designation || !countryCode || !mobileNumber || !password) {
      return {
        success: false,
        message: 'Name, designation, country code, mobile number, and password are required',
      };
    }

    const normalizedDesignation = designation.trim().toLowerCase();
    if (!ENGINEERING_DESIGNATIONS.includes(normalizedDesignation)) {
      return {
        success: false,
        message: `Invalid designation. Must be one of: ${ENGINEERING_DESIGNATIONS.join(', ')}`,
      };
    }

    const mobileRegex = /^\d{10,15}$/;
    if (!mobileRegex.test(mobileNumber)) {
      return { success: false, message: 'Invalid mobile number format' };
    }

    if (password.length < 6) {
      return { success: false, message: 'Password must be at least 6 characters long' };
    }

    const existingUser = await prisma.users.findUnique({
      where: {
        country_code_mobile_number: {
          country_code: countryCode,
          mobile_number: mobileNumber,
        },
      },
    });

    if (existingUser) {
      return { success: false, message: 'User with this mobile number already exists' };
    }

    const saltRounds = 10;
    const passwordHash = await bcrypt.hash(password, saltRounds);

    const user = await prisma.users.create({
      data: {
        full_name: fullName.trim(),
        country_code: countryCode,
        mobile_number: mobileNumber,
        password_hash: passwordHash,
        role: normalizedDesignation,
        designation: normalizedDesignation,
        office: office?.trim() || null,
        aadhar_number: null,
      },
    });

    const tokenPayload = {
      id: user.id,
      mobile_number: user.mobile_number,
      country_code: user.country_code,
      role: normalizedDesignation,
    };

    const token = generateToken(tokenPayload);
    const refreshToken = generateRefreshToken(tokenPayload);

    const userData = {
      id: user.id,
      mobile_number: user.mobile_number,
      country_code: user.country_code,
      full_name: user.full_name,
      role: normalizedDesignation,
      designation: user.designation,
      office: user.office,
      profile_image_url: null,
      created_at: user.created_at,
      last_login_at: null,
    };

    return {
      success: true,
      message: 'Official registered successfully',
      token,
      refreshToken,
      user: userData,
    };
  } catch (error) {
    console.error('Error in registerOfficial:', error);
    return { success: false, message: 'Failed to register official. Please try again.' };
  }
};

/**
 * Login with mobile number and password.
 * Government officials (se/ee/dee/ae) receive an OTP instead of tokens.
 * Non-gov users: device_id and android_id enable single-device login enforcement.
 */
const login = async (mobileNumber, password, countryCode = null, deviceId = null, androidId = null) => {
  try {
    if (!mobileNumber || !password) {
      return { success: false, message: 'Mobile number and password are required' };
    }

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
      user = await prisma.users.findFirst({ where: { mobile_number: mobileNumber } });
    }

    if (!user) {
      return { success: false, message: 'Invalid mobile number or password' };
    }

    if (!user.password_hash) {
      return { success: false, message: 'Password not set. Please contact administrator.' };
    }

    const isPasswordValid = await bcrypt.compare(password, user.password_hash);
    if (!isPasswordValid) {
      return { success: false, message: 'Invalid mobile number or password' };
    }

    const effectiveRole = normalizeRole(user.role);
    const isGovOfficial = ENGINEERING_DESIGNATIONS.includes(effectiveRole);

    if (isGovOfficial) {
      // OTP is sent and verified client-side via MSG91 SDK.
      // Backend only signals that 2FA is required.
      return {
        success: true,
        requires_otp: true,
        message: 'Please verify OTP sent to your mobile number',
        country_code: user.country_code,
        mobile_number: user.mobile_number,
      };
    }

    // Device conflict check for non-gov users
    if (deviceId) {
      const activeDevice = await prisma.user_devices.findFirst({
        where: { user_id: user.id, is_active: true },
      });

      if (activeDevice && activeDevice.device_id !== deviceId) {
        return {
          success: false,
          device_conflict: true,
          message: 'You are currently logged in on another device.',
        };
      }

      // Upsert device as active (deactivate others in same transaction)
      await prisma.$transaction([
        prisma.user_devices.updateMany({
          where: { user_id: user.id, is_active: true },
          data: { is_active: false },
        }),
        prisma.user_devices.upsert({
          where: { user_id_device_id: { user_id: user.id, device_id: deviceId } },
          update: { is_active: true, android_id: androidId ?? null, last_login_at: new Date() },
          create: { user_id: user.id, device_id: deviceId, android_id: androidId ?? null, is_active: true },
        }),
      ]);
    }

    // Regular user: update last_login_at and return tokens
    const updatedUser = await prisma.users.update({
      where: { id: user.id },
      data: { last_login_at: new Date() },
    });

    const tokenPayload = {
      id: updatedUser.id,
      mobile_number: updatedUser.mobile_number,
      country_code: updatedUser.country_code,
      role: effectiveRole,
      ...(deviceId && { device_id: deviceId }),
    };

    const token = generateToken(tokenPayload);
    const refreshToken = generateRefreshToken(tokenPayload);

    const userData = {
      id: updatedUser.id,
      mobile_number: updatedUser.mobile_number,
      country_code: updatedUser.country_code,
      full_name: updatedUser.full_name,
      role: effectiveRole,
      designation: updatedUser.designation,
      office: updatedUser.office,
      is_mobile_verified: updatedUser.is_mobile_verified,
      profile_image_url: updatedUser.profile_image_url,
      created_at: updatedUser.created_at,
      last_login_at: updatedUser.last_login_at,
    };

    return { success: true, message: 'Login successful', token, refreshToken, user: userData };
  } catch (error) {
    console.error('Error in login:', error);
    return { success: false, message: 'Failed to login. Please try again.' };
  }
};

/**
 * Force login: validate credentials, deactivate all other devices, activate new device, issue tokens.
 */
const forceLogin = async (mobileNumber, password, countryCode = null, deviceId = null, androidId = null) => {
  try {
    if (!mobileNumber || !password || !deviceId) {
      return { success: false, message: 'Mobile number, password, and device ID are required' };
    }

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
      user = await prisma.users.findFirst({ where: { mobile_number: mobileNumber } });
    }

    if (!user) {
      return { success: false, message: 'Invalid mobile number or password' };
    }

    if (!user.password_hash) {
      return { success: false, message: 'Password not set. Please contact administrator.' };
    }

    const isPasswordValid = await bcrypt.compare(password, user.password_hash);
    if (!isPasswordValid) {
      return { success: false, message: 'Invalid mobile number or password' };
    }

    const effectiveRole = normalizeRole(user.role);

    // Deactivate all devices, activate new one (single transaction)
    await prisma.$transaction([
      prisma.user_devices.updateMany({
        where: { user_id: user.id },
        data: { is_active: false },
      }),
      prisma.user_devices.upsert({
        where: { user_id_device_id: { user_id: user.id, device_id: deviceId } },
        update: { is_active: true, android_id: androidId ?? null, last_login_at: new Date() },
        create: { user_id: user.id, device_id: deviceId, android_id: androidId ?? null, is_active: true },
      }),
    ]);

    // Update last_login_at
    const updatedUser = await prisma.users.update({
      where: { id: user.id },
      data: { last_login_at: new Date() },
    });

    const tokenPayload = {
      id: updatedUser.id,
      mobile_number: updatedUser.mobile_number,
      country_code: updatedUser.country_code,
      role: effectiveRole,
      device_id: deviceId,
    };

    const token = generateToken(tokenPayload);
    const refreshToken = generateRefreshToken(tokenPayload);

    const userData = {
      id: updatedUser.id,
      mobile_number: updatedUser.mobile_number,
      country_code: updatedUser.country_code,
      full_name: updatedUser.full_name,
      role: effectiveRole,
      designation: updatedUser.designation,
      office: updatedUser.office,
      is_mobile_verified: updatedUser.is_mobile_verified,
      profile_image_url: updatedUser.profile_image_url,
      created_at: updatedUser.created_at,
      last_login_at: updatedUser.last_login_at,
    };

    return { success: true, message: 'Force login successful', token, refreshToken, user: userData };
  } catch (error) {
    console.error('Error in forceLogin:', error);
    return { success: false, message: 'Failed to force login. Please try again.' };
  }
};

/**
 * Issue login tokens for a government official after client-side MSG91 OTP
 * verification. The OTP is verified entirely on the Flutter client via the
 * MSG91 SendOTP SDK, so this endpoint only needs to look up the user, confirm
 * they are an engineering official, and return JWT tokens.
 */
const verifyLoginOtp = async (countryCode, mobileNumber) => {
  try {
    const user = await prisma.users.findUnique({
      where: {
        country_code_mobile_number: {
          country_code: countryCode,
          mobile_number: mobileNumber,
        },
      },
    });

    if (!user) {
      return { success: false, message: 'User not found' };
    }

    if (!ENGINEERING_DESIGNATIONS.includes(normalizeRole(user.role))) {
      return { success: false, message: 'Unauthorized' };
    }

    // Update last_login_at
    const updatedUser = await prisma.users.update({
      where: { id: user.id },
      data: { last_login_at: new Date() },
    });

    const effectiveRole = normalizeRole(updatedUser.role);
    const tokenPayload = {
      id: updatedUser.id,
      mobile_number: updatedUser.mobile_number,
      country_code: updatedUser.country_code,
      role: effectiveRole,
    };

    const token = generateToken(tokenPayload);
    const refreshToken = generateRefreshToken(tokenPayload);

    const userData = {
      id: updatedUser.id,
      mobile_number: updatedUser.mobile_number,
      country_code: updatedUser.country_code,
      full_name: updatedUser.full_name,
      role: effectiveRole,
      designation: updatedUser.designation,
      office: updatedUser.office,
      is_mobile_verified: updatedUser.is_mobile_verified,
      profile_image_url: updatedUser.profile_image_url,
      created_at: updatedUser.created_at,
      last_login_at: updatedUser.last_login_at,
    };

    return { success: true, message: 'Login successful', token, refreshToken, user: userData };
  } catch (error) {
    console.error('Error in verifyLoginOtp:', error);
    return { success: false, message: 'Failed to verify OTP. Please try again.' };
  }
};

/**
 * Validate user exists for forgot password flow.
 * OTP is sent client-side via MSG91 SDK.
 */
const sendForgotPasswordOtp = async (countryCode, mobileNumber) => {
  try {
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
      user = await prisma.users.findFirst({ where: { mobile_number: mobileNumber } });
    }

    if (!user) {
      return { success: false, message: 'User not found with this mobile number' };
    }

    console.log(`[FORGOT PASSWORD] User validated: ${user.country_code}${user.mobile_number}`);
    return { success: true, message: 'User verified. OTP will be sent via MSG91.' };
  } catch (error) {
    console.error('Error in sendForgotPasswordOtp:', error);
    return { success: false, message: 'Failed to verify user. Please try again.' };
  }
};

/**
 * Reset password after OTP verification (done client-side via MSG91).
 * OTP parameter is included but not validated here (verified client-side).
 */
const resetPassword = async (countryCode, mobileNumber, otp, newPassword) => {
  try {
    if (!newPassword || newPassword.length < 6) {
      return { success: false, message: 'Password must be at least 6 characters long' };
    }

    // Find user by country code and mobile number
    let user = await prisma.users.findUnique({
      where: {
        country_code_mobile_number: {
          country_code: countryCode,
          mobile_number: mobileNumber,
        },
      },
    });

    if (!user) {
      user = await prisma.users.findFirst({ where: { mobile_number: mobileNumber } });
    }

    if (!user) {
      return { success: false, message: 'User not found' };
    }

    // Hash new password and update
    const passwordHash = await bcrypt.hash(newPassword, 10);
    await prisma.users.update({
      where: { id: user.id },
      data: { password_hash: passwordHash },
    });

    console.log(`[PASSWORD RESET] User ${user.country_code}${user.mobile_number} password reset successfully`);
    return { success: true, message: 'Password reset successfully' };
  } catch (error) {
    console.error('Error in resetPassword:', error);
    return { success: false, message: 'Failed to reset password. Please try again.' };
  }
};

/**
 * Change password for an authenticated user.
 */
const changePassword = async (userId, currentPassword, newPassword) => {
  try {
    if (!newPassword || newPassword.length < 6) {
      return { success: false, message: 'New password must be at least 6 characters long' };
    }

    const user = await prisma.users.findUnique({ where: { id: userId } });

    if (!user) {
      return { success: false, message: 'User not found' };
    }

    if (!user.password_hash) {
      return { success: false, message: 'No password set for this account' };
    }

    const isValid = await bcrypt.compare(currentPassword, user.password_hash);
    if (!isValid) {
      return { success: false, message: 'Current password is incorrect' };
    }

    const passwordHash = await bcrypt.hash(newPassword, 10);
    await prisma.users.update({ where: { id: userId }, data: { password_hash: passwordHash } });

    return { success: true, message: 'Password changed successfully' };
  } catch (error) {
    console.error('Error in changePassword:', error);
    return { success: false, message: 'Failed to change password. Please try again.' };
  }
};

/**
 * Admin: Update any user's password by mobile number.
 * No OTP or current password verification required.
 */
const adminUpdateUserPassword = async (mobileNumber, newPassword) => {
  try {
    if (!mobileNumber || !newPassword) {
      return { success: false, message: 'Mobile number and new password are required' };
    }

    if (newPassword.length < 6) {
      return { success: false, message: 'Password must be at least 6 characters long' };
    }

    // Find user by mobile number (try with country code first, then fallback)
    let user = await prisma.users.findFirst({
      where: { mobile_number: mobileNumber },
    });

    if (!user) {
      return { success: false, message: 'User not found' };
    }

    // Hash new password and update
    const passwordHash = await bcrypt.hash(newPassword, 10);
    const updatedUser = await prisma.users.update({
      where: { id: user.id },
      data: { password_hash: passwordHash },
      select: {
        id: true,
        full_name: true,
        mobile_number: true,
        country_code: true,
        role: true,
      },
    });

    console.log(`[ADMIN PASSWORD UPDATE] Admin updated password for user ${user.country_code}${user.mobile_number}`);
    return {
      success: true,
      message: 'User password updated successfully',
      user: updatedUser,
    };
  } catch (error) {
    console.error('Error in adminUpdateUserPassword:', error);
    return { success: false, message: 'Failed to update user password. Please try again.' };
  }
};

/**
 * Admin: Update any user's details (name, email, mobile number) by mobile number.
 * Mobile number updates require validation to ensure it's not already registered.
 */
const adminUpdateUserDetails = async (mobileNumber, updateData) => {
  try {
    if (!mobileNumber) {
      return { success: false, message: 'Mobile number is required' };
    }

    // Find user by mobile number
    let user = await prisma.users.findFirst({
      where: { mobile_number: mobileNumber },
    });

    if (!user) {
      return { success: false, message: 'User not found' };
    }

    const dataToUpdate = {};

    // Validate and prepare update data
    if (updateData.full_name !== undefined) {
      const name = String(updateData.full_name).trim();
      if (name.length < 2) {
        return { success: false, message: 'Full name must be at least 2 characters' };
      }
      dataToUpdate.full_name = name;
    }

    if (updateData.email !== undefined) {
      const email = String(updateData.email).trim();
      if (email && !email.match(/^\S+@\S+\.\S+$/)) {
        return { success: false, message: 'Invalid email format' };
      }
      // Check if email is already in use by another user
      if (email) {
        const existingEmail = await prisma.users.findUnique({
          where: { email },
        });
        if (existingEmail && existingEmail.id !== user.id) {
          return { success: false, message: 'Email is already registered' };
        }
      }
      dataToUpdate.email = email || null;
    }

    if (updateData.mobile_number !== undefined) {
      const newMobileNumber = String(updateData.mobile_number).trim();
      const mobileRegex = /^\d{10,15}$/;
      if (!mobileRegex.test(newMobileNumber)) {
        return { success: false, message: 'Invalid mobile number format' };
      }
      // Check if new mobile number is already in use by another user
      const existingMobile = await prisma.users.findFirst({
        where: {
          mobile_number: newMobileNumber,
          id: { not: user.id },
        },
      });
      if (existingMobile) {
        return { success: false, message: 'Mobile number is already registered' };
      }
      dataToUpdate.mobile_number = newMobileNumber;
    }

    // If no valid updates, return error
    if (Object.keys(dataToUpdate).length === 0) {
      return { success: false, message: 'No valid fields to update' };
    }

    // Update user details
    const updatedUser = await prisma.users.update({
      where: { id: user.id },
      data: dataToUpdate,
      select: {
        id: true,
        full_name: true,
        email: true,
        mobile_number: true,
        country_code: true,
        role: true,
      },
    });

    console.log(`[ADMIN UPDATE DETAILS] Admin updated details for user ${user.country_code}${user.mobile_number}`);
    return {
      success: true,
      message: 'User details updated successfully',
      user: updatedUser,
    };
  } catch (error) {
    console.error('Error in adminUpdateUserDetails:', error);
    return { success: false, message: 'Failed to update user details. Please try again.' };
  }
};

module.exports = {
  register,
  registerOfficial,
  login,
  forceLogin,
  verifyLoginOtp,
  sendForgotPasswordOtp,
  resetPassword,
  changePassword,
  adminUpdateUserPassword,
  adminUpdateUserDetails,
  VALID_ROLES,
  ENGINEERING_DESIGNATIONS,
  normalizeRole,
};
