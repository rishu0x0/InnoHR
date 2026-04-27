import '../models/user_model.dart';
import '../services/api_service.dart';
import '../utils/constants.dart';

class AuthService {
  final ApiService _apiService = ApiService();

  /// Login with mobile number and password.
  /// Returns requires_otp: true for government officials.
  /// Optional device_id and android_id enable single-device login on non-gov accounts.
  Future<Map<String, dynamic>> login({
    required String mobileNumber,
    required String password,
    String? deviceId,
    String? androidId,
  }) async {
    try {
      final body = {
        'mobile_number': mobileNumber,
        'password': password,
        if (deviceId != null) 'device_id': deviceId,
        if (androidId != null) 'android_id': androidId,
      };

      final response = await _apiService.post(Constants.loginEndpoint, body);

      if (response['success'] == true && response['data'] != null) {
        final data = response['data'] as Map<String, dynamic>;

        if (data['requires_otp'] == true) {
          return {
            'success': true,
            'requires_otp': true,
            'message': response['message'] as String? ?? 'OTP sent',
            'country_code': data['country_code'] as String,
            'mobile_number': data['mobile_number'] as String,
          };
        }

        final token = data['token'] as String;
        final refreshToken = data['refreshToken'] as String?;
        final userJson = data['user'] as Map<String, dynamic>;
        final user = UserModel.fromJson(userJson);

        return {
          'success': true,
          'message': response['message'] as String? ?? 'Login successful',
          'token': token,
          'refreshToken': refreshToken,
          'user': user,
        };
      } else {
        throw Exception(response['message'] as String? ?? 'Login failed');
      }
    } on ApiException {
      rethrow; // Preserve ApiException type for device conflict handling
    } catch (e) {
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Force login: deactivate other devices and log in from new device.
  /// Re-validates credentials before forcing the logout of other devices.
  Future<Map<String, dynamic>> forceLogin({
    required String mobileNumber,
    required String password,
    String? deviceId,
    String? androidId,
  }) async {
    try {
      final body = {
        'mobile_number': mobileNumber,
        'password': password,
        if (deviceId != null) 'device_id': deviceId,
        if (androidId != null) 'android_id': androidId,
      };

      final response = await _apiService.post(Constants.forceLoginEndpoint, body);

      if (response['success'] == true && response['data'] != null) {
        final data = response['data'] as Map<String, dynamic>;

        final token = data['token'] as String;
        final refreshToken = data['refreshToken'] as String?;
        final userJson = data['user'] as Map<String, dynamic>;
        final user = UserModel.fromJson(userJson);

        return {
          'success': true,
          'message': response['message'] as String? ?? 'Force login successful',
          'token': token,
          'refreshToken': refreshToken,
          'user': user,
        };
      } else {
        throw Exception(response['message'] as String? ?? 'Force login failed');
      }
    } on ApiException {
      rethrow;
    } catch (e) {
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Issue login tokens for government officials after client-side MSG91 OTP verification.
  Future<Map<String, dynamic>> verifyLoginOtp({
    required String countryCode,
    required String mobileNumber,
  }) async {
    try {
      final response = await _apiService.post(Constants.verifyLoginOtpEndpoint, {
        'country_code': countryCode,
        'mobile_number': mobileNumber,
      });

      if (response['success'] == true && response['data'] != null) {
        final data = response['data'] as Map<String, dynamic>;
        final token = data['token'] as String;
        final refreshToken = data['refreshToken'] as String?;
        final userJson = data['user'] as Map<String, dynamic>;
        final user = UserModel.fromJson(userJson);

        return {
          'success': true,
          'message': response['message'] as String? ?? 'Login successful',
          'token': token,
          'refreshToken': refreshToken,
          'user': user,
        };
      } else {
        throw Exception(response['message'] as String? ?? 'OTP verification failed');
      }
    } catch (e) {
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Register a new worker
  Future<Map<String, dynamic>> register({
    String? fullName,
    required String countryCode,
    required String mobileNumber,
    required String password,
    String? email,
    String? role,
    String? profileImagePath,
    String? aadharNumber,
    String? aadharCardPath,
    String? passbookPath,
  }) async {
    try {
      Map<String, dynamic> response;

      if ((profileImagePath != null && profileImagePath.isNotEmpty) ||
          (aadharCardPath != null && aadharCardPath.isNotEmpty) ||
          (passbookPath != null && passbookPath.isNotEmpty)) {
        final fields = <String, String>{
          'country_code': countryCode,
          'mobile_number': mobileNumber,
          'password': password,
        };

        if (email != null && email.isNotEmpty) fields['email'] = email;
        if (fullName != null && fullName.isNotEmpty) fields['full_name'] = fullName;
        if (role != null && role.isNotEmpty) fields['role'] = role;
        if (aadharNumber != null && aadharNumber.isNotEmpty) fields['aadhar_number'] = aadharNumber;

        final files = <String, String>{};
        if (profileImagePath != null && profileImagePath.isNotEmpty) files['profile_image'] = profileImagePath;
        if (aadharCardPath != null && aadharCardPath.isNotEmpty) files['aadhar_card'] = aadharCardPath;
        if (passbookPath != null && passbookPath.isNotEmpty) files['passbook'] = passbookPath;

        response = await _apiService.postMultipart(Constants.registerEndpoint, fields, files);
      } else {
        final body = <String, dynamic>{
          'country_code': countryCode,
          'mobile_number': mobileNumber,
          'password': password,
        };

        if (email != null && email.isNotEmpty) body['email'] = email;
        if (fullName != null) body['full_name'] = fullName;
        if (role != null) body['role'] = role;
        if (aadharNumber != null && aadharNumber.isNotEmpty) body['aadhar_number'] = aadharNumber;

        response = await _apiService.post(Constants.registerEndpoint, body);
      }

      if (response['success'] == true && response['data'] != null) {
        final data = response['data'] as Map<String, dynamic>;
        final user = UserModel.fromJson(data['user'] as Map<String, dynamic>);
        return {
          'success': true,
          'message': response['message'] as String? ?? 'Registration successful',
          'user': user,
        };
      } else {
        throw Exception(response['message'] as String? ?? 'Registration failed');
      }
    } catch (e) {
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Register a Government Official (SE/EE/DEE/AE)
  Future<Map<String, dynamic>> registerOfficial({
    required String fullName,
    required String designation,
    String? office,
    required String countryCode,
    required String mobileNumber,
    required String password,
  }) async {
    try {
      final response = await _apiService.post(Constants.registerOfficialEndpoint, {
        'full_name': fullName,
        'designation': designation,
        'office': office ?? '',
        'country_code': countryCode,
        'mobile_number': mobileNumber,
        'password': password,
      });

      if (response['success'] == true && response['data'] != null) {
        final data = response['data'] as Map<String, dynamic>;
        final token = data['token'] as String;
        final refreshToken = data['refreshToken'] as String?;
        final user = UserModel.fromJson(data['user'] as Map<String, dynamic>);

        return {
          'success': true,
          'message': response['message'] as String? ?? 'Registration successful',
          'token': token,
          'refreshToken': refreshToken,
          'user': user,
        };
      } else {
        throw Exception(response['message'] as String? ?? 'Registration failed');
      }
    } catch (e) {
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Send OTP to mobile for forgot password
  Future<Map<String, dynamic>> forgotPassword({
    required String mobileNumber,
    String countryCode = '+91',
  }) async {
    try {
      final response = await _apiService.post(Constants.forgotPasswordEndpoint, {
        'mobile_number': mobileNumber,
        'country_code': countryCode,
      });
      return {
        'success': response['success'] == true,
        'message': response['message'] as String? ?? '',
      };
    } catch (e) {
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Reset password using OTP
  Future<Map<String, dynamic>> resetPassword({
    required String mobileNumber,
    required String countryCode,
    required String otp,
    required String newPassword,
  }) async {
    try {
      final response = await _apiService.post(Constants.resetPasswordEndpoint, {
        'mobile_number': mobileNumber,
        'country_code': countryCode,
        'otp': otp,
        'new_password': newPassword,
      });
      return {
        'success': response['success'] == true,
        'message': response['message'] as String? ?? '',
      };
    } catch (e) {
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Change password for the authenticated user
  Future<Map<String, dynamic>> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      final response = await _apiService.post(Constants.changePasswordEndpoint, {
        'current_password': currentPassword,
        'new_password': newPassword,
      });
      return {
        'success': response['success'] == true,
        'message': response['message'] as String? ?? '',
      };
    } catch (e) {
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Send Aadhaar OTP (worker registration)
  Future<Map<String, dynamic>> sendAadhaarOtp(String aadhaarNumber) async {
    try {
      return await _apiService.post(Constants.sendAadhaarOtpEndpoint, {
        'aadhaar_number': aadhaarNumber,
      });
    } catch (e) {
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Verify Aadhaar OTP (worker registration)
  Future<Map<String, dynamic>> verifyAadhaarOtp(String aadhaarNumber, String otp) async {
    try {
      return await _apiService.post(Constants.verifyAadhaarOtpEndpoint, {
        'aadhaar_number': aadhaarNumber,
        'otp': otp,
      });
    } catch (e) {
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Send OTP to mobile (official registration)
  Future<Map<String, dynamic>> sendMobileOtp(String countryCode, String mobileNumber) async {
    try {
      return await _apiService.post(Constants.sendMobileOtpEndpoint, {
        'country_code': countryCode,
        'mobile_number': mobileNumber,
      });
    } catch (e) {
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Verify mobile OTP (official registration)
  Future<Map<String, dynamic>> verifyMobileOtp(String countryCode, String mobileNumber, String otp) async {
    try {
      return await _apiService.post(Constants.verifyMobileOtpEndpoint, {
        'country_code': countryCode,
        'mobile_number': mobileNumber,
        'otp': otp,
      });
    } catch (e) {
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Get current user information
  Future<UserModel> getCurrentUser() async {
    try {
      final response = await _apiService.get(Constants.getMeEndpoint);

      if (response['success'] == true && response['data'] != null) {
        final data = response['data'] as Map<String, dynamic>;
        return UserModel.fromJson(data['user'] as Map<String, dynamic>);
      } else {
        throw Exception('Failed to get user information');
      }
    } catch (e) {
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Refresh the access token using a refresh token
  Future<Map<String, dynamic>> refreshAccessToken({required String refreshToken}) async {
    try {
      final response = await _apiService.post(Constants.refreshEndpoint, {
        'refreshToken': refreshToken,
      });

      if (response['success'] == true && response['data'] != null) {
        final data = response['data'] as Map<String, dynamic>;
        final newToken = data['token'] as String;
        final newRefreshToken = data['refreshToken'] as String?;
        final user = UserModel.fromJson(data['user'] as Map<String, dynamic>);

        return {
          'success': true,
          'token': newToken,
          'refreshToken': newRefreshToken,
          'user': user,
        };
      } else {
        throw Exception(response['message'] as String? ?? 'Token refresh failed');
      }
    } catch (e) {
      throw Exception(e.toString().replaceFirst('Exception: ', ''));
    }
  }
}
