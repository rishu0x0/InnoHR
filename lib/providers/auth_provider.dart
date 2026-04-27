import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/secure_storage_service.dart';
import '../services/device_service.dart';
import '../utils/constants.dart';
import '../utils/role_utils.dart';

class AuthProvider with ChangeNotifier implements WidgetsBindingObserver {
  final AuthService _authService = AuthService();
  final ApiService _apiService = ApiService();
  final SecureStorageService _secureStorage = SecureStorageService();

  UserModel? _user;
  String? _token;
  String? _refreshToken;
  bool _isLoading = false;
  String? _errorMessage;

  // Government official 2FA state — cleared once OTP is verified or cancelled
  bool _requiresLoginOtp = false;
  String? _pendingOtpCountryCode;
  String? _pendingOtpMobileNumber;

  // Single-device login state
  bool _deviceConflict = false;
  String? _pendingDeviceId;
  String? _pendingAndroidId;

  UserModel? get user => _user;
  String? get token => _token;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isAuthenticated => _token != null && _user != null;
  bool get requiresLoginOtp => _requiresLoginOtp;
  String? get pendingOtpCountryCode => _pendingOtpCountryCode;
  String? get pendingOtpMobileNumber => _pendingOtpMobileNumber;
  bool get deviceConflict => _deviceConflict;

  AuthProvider() {
    WidgetsBinding.instance.addObserver(this);
    _loadAuthData();
    _apiService.setDeviceInactiveCallback(_handleDeviceInactive);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused &&
        RoleUtils.isEngineeringRole(_user?.role)) {
      _token = null;
      _refreshToken = null;
      _user = null;
      _requiresLoginOtp = false;
      _pendingOtpCountryCode = null;
      _pendingOtpMobileNumber = null;
      _apiService.setToken(null);
      notifyListeners();
    }
  }

  @override
  void didChangeAccessibilityFeatures() {}

  @override
  void didChangeLocales(List<Locale>? locales) {}

  @override
  void didChangeMetrics() {}

  @override
  void didChangePlatformBrightness() {}

  @override
  void didChangeTextScaleFactor() {}

  @override
  Future<bool> didPopRoute() async => false;

  @override
  Future<bool> didPushRoute(String route) async => false;

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async => false;

  @override
  void didChangeViewFocus(dynamic event) {}

  @override
  void didHaveMemoryPressure() {}

  @override
  bool handleCancelBackGesture() => false;

  @override
  bool handleCommitBackGesture() => false;

  bool handlePopBackGesture(dynamic details) => false;

  @override
  bool handleStartBackGesture(dynamic event) => false;

  @override
  void handleUpdateBackGestureProgress(dynamic event) {}

  @override
  noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #didRequestAppExit) {
      return Future.value(null);
    }
    return super.noSuchMethod(invocation);
  }

  Future<void> _loadAuthData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final secureToken = await _secureStorage.readToken();
      final secureRefreshToken = await _secureStorage.readRefreshToken();
      final legacyToken = prefs.getString(Constants.tokenKey);
      final userJsonString = prefs.getString(Constants.userKey);

      final token = secureToken ?? legacyToken;

      if (token != null && userJsonString != null) {
        _token = token;
        _apiService.setToken(token);
        try {
          final userJson = jsonDecode(userJsonString) as Map<String, dynamic>;
          _user = UserModel.fromJson(userJson);
          _refreshToken = secureRefreshToken;

          if (secureToken == null) {
            await _secureStorage.saveAuthSession(
              token: token,
              userId: _user!.id,
              role: RoleUtils.normalizeRole(_user!.role),
              name: _user!.fullName,
              refreshToken: secureRefreshToken,
            );
          }
          await RoleUtils.updateCachedRole(_user!.role);
          notifyListeners();

          if (secureRefreshToken != null) {
            _silentRefresh(secureRefreshToken);
          }
        } catch (e) {
          debugPrint('Error parsing user data: $e');
          if (secureRefreshToken != null) {
            final refreshed = await _tryRefresh(secureRefreshToken);
            if (!refreshed) await _clearAuthData();
          } else {
            await _clearAuthData();
          }
        }
      } else if (secureRefreshToken != null) {
        debugPrint('No access token found. Attempting refresh...');
        final refreshed = await _tryRefresh(secureRefreshToken);
        if (!refreshed) await _clearAuthData();
      }
    } catch (e) {
      debugPrint('Error loading auth data: $e');
    }
  }

  Future<bool> _tryRefresh(String refreshToken) async {
    try {
      final result = await _authService.refreshAccessToken(refreshToken: refreshToken);

      if (result['success'] == true) {
        _token = result['token'] as String;
        _refreshToken = result['refreshToken'] as String?;
        _user = result['user'] as UserModel;
        _apiService.setToken(_token);

        await _saveAuthData(_token!, _user!, refreshToken: _refreshToken);
        await RoleUtils.updateCachedRole(_user!.role);
        notifyListeners();
        return true;
      }
    } catch (e) {
      debugPrint('Refresh token failed: $e');
    }
    return false;
  }

  Future<void> _silentRefresh(String refreshToken) async {
    try {
      final result = await _authService.refreshAccessToken(refreshToken: refreshToken);

      if (result['success'] == true) {
        _token = result['token'] as String;
        _refreshToken = result['refreshToken'] as String?;
        _user = result['user'] as UserModel;
        _apiService.setToken(_token);

        await _saveAuthData(_token!, _user!, refreshToken: _refreshToken);
        await RoleUtils.updateCachedRole(_user!.role);
        notifyListeners();
        debugPrint('Silent token refresh successful');
      }
    } catch (e) {
      debugPrint('Silent refresh failed (non-critical): $e');
    }
  }

  Future<bool> attemptRefresh() async {
    if (_refreshToken == null) return false;
    return _tryRefresh(_refreshToken!);
  }

  Future<void> _saveAuthData(String token, UserModel user, {String? refreshToken}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(Constants.userKey, jsonEncode(user.toJson()));
      await _secureStorage.saveAuthSession(
        token: token,
        userId: user.id,
        role: RoleUtils.normalizeRole(user.role),
        name: user.fullName,
        refreshToken: refreshToken,
      );
    } catch (e) {
      debugPrint('Error saving auth data: $e');
    }
  }

  Future<void> _clearAuthData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(Constants.userKey);
      await prefs.remove(Constants.tokenKey);
      await _secureStorage.clearAuthSession();
    } catch (e) {
      debugPrint('Error clearing auth data: $e');
    }
  }

  /// Login with mobile number and password.
  /// Returns true when either login completed or an OTP was sent (check requiresLoginOtp).
  /// Device identifiers are collected for single-device login enforcement on non-gov accounts.
  Future<bool> login({
    required String mobileNumber,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    _requiresLoginOtp = false;
    _deviceConflict = false;
    notifyListeners();

    try {
      // Get device identifiers for single-device login
      final deviceInfo = await DeviceService().getDeviceIdentifiers();
      _pendingDeviceId = deviceInfo['device_id'];
      _pendingAndroidId = deviceInfo['android_id'];

      final result = await _authService.login(
        mobileNumber: mobileNumber,
        password: password,
        deviceId: _pendingDeviceId,
        androidId: _pendingAndroidId,
      );

      if (result['success'] == true) {
        if (result['requires_otp'] == true) {
          // Government official — OTP sent, wait for verification
          _requiresLoginOtp = true;
          _pendingOtpCountryCode = result['country_code'] as String;
          _pendingOtpMobileNumber = result['mobile_number'] as String;
          _isLoading = false;
          notifyListeners();
          return true;
        }

        // Regular user — set tokens and save to persistent storage
        _token = result['token'] as String;
        _refreshToken = result['refreshToken'] as String?;
        _user = result['user'] as UserModel;
        _apiService.setToken(_token);

        await _saveAuthData(_token!, _user!, refreshToken: _refreshToken);
        await RoleUtils.updateCachedRole(_user!.role);

        _isLoading = false;
        _errorMessage = null;
        notifyListeners();
        return true;
      } else {
        _isLoading = false;
        _errorMessage = result['message'] as String? ?? 'Login failed';
        notifyListeners();
        return false;
      }
    } on ApiException catch (e) {
      _isLoading = false;
      if (e.code == 'DEVICE_CONFLICT') {
        _deviceConflict = true;
        _errorMessage = e.message;
      } else {
        _errorMessage = e.message;
      }
      notifyListeners();
      return false;
    } catch (e) {
      _isLoading = false;
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  /// Issue login tokens for government officials after MSG91 OTP verification.
  /// Call this only AFTER MSG91 client-side OTP verification succeeds.
  /// Tokens are stored IN MEMORY ONLY — not persisted to disk.
  /// When the app is killed and restarted, the official must log in again.
  Future<bool> verifyLoginOtp() async {
    if (_pendingOtpCountryCode == null || _pendingOtpMobileNumber == null) return false;

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _authService.verifyLoginOtp(
        countryCode: _pendingOtpCountryCode!,
        mobileNumber: _pendingOtpMobileNumber!,
      );

      if (result['success'] == true) {
        _token = result['token'] as String;
        _refreshToken = result['refreshToken'] as String?;
        _user = result['user'] as UserModel;
        _apiService.setToken(_token);

        // Intentionally NOT calling _saveAuthData — government official tokens
        // live in memory only and are cleared when the app is removed from background.
        await RoleUtils.updateCachedRole(_user!.role);

        _requiresLoginOtp = false;
        _pendingOtpCountryCode = null;
        _pendingOtpMobileNumber = null;
        _isLoading = false;
        _errorMessage = null;
        notifyListeners();
        return true;
      } else {
        _isLoading = false;
        _errorMessage = result['message'] as String? ?? 'Failed to issue tokens';
        notifyListeners();
        return false;
      }
    } catch (e) {
      _isLoading = false;
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  /// Cancel the pending OTP flow (user dismissed the OTP sheet).
  void cancelLoginOtp() {
    _requiresLoginOtp = false;
    _pendingOtpCountryCode = null;
    _pendingOtpMobileNumber = null;
    notifyListeners();
  }

  /// Register a new worker (for admin use)
  Future<bool> register({
    String? fullName,
    required String countryCode,
    required String mobileNumber,
    required String password,
    String? role,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _authService.register(
        fullName: fullName,
        countryCode: countryCode,
        mobileNumber: mobileNumber,
        password: password,
        role: role,
      );

      _isLoading = false;
      if (result['success'] == true) {
        _errorMessage = null;
        notifyListeners();
        return true;
      } else {
        _errorMessage = result['message'] as String? ?? 'Registration failed';
        notifyListeners();
        return false;
      }
    } catch (e) {
      _isLoading = false;
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  /// Register a Government Official and auto-login
  Future<bool> registerOfficial({
    required String fullName,
    required String designation,
    String? office,
    required String countryCode,
    required String mobileNumber,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _authService.registerOfficial(
        fullName: fullName,
        designation: designation,
        office: office,
        countryCode: countryCode,
        mobileNumber: mobileNumber,
        password: password,
      );

      if (result['success'] == true) {
        _token = result['token'] as String;
        _refreshToken = result['refreshToken'] as String?;
        _user = result['user'] as UserModel;
        _apiService.setToken(_token);

        await _saveAuthData(_token!, _user!, refreshToken: _refreshToken);
        await RoleUtils.updateCachedRole(_user!.role);

        _isLoading = false;
        _errorMessage = null;
        notifyListeners();
        return true;
      } else {
        _isLoading = false;
        _errorMessage = result['message'] as String? ?? 'Registration failed';
        notifyListeners();
        return false;
      }
    } catch (e) {
      _isLoading = false;
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  /// Send OTP to mobile for forgot password
  Future<bool> forgotPassword({
    required String mobileNumber,
    String countryCode = '+91',
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _authService.forgotPassword(
        mobileNumber: mobileNumber,
        countryCode: countryCode,
      );
      _isLoading = false;
      notifyListeners();
      return result['success'] == true;
    } catch (e) {
      _isLoading = false;
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  /// Reset password using OTP
  Future<bool> resetPassword({
    required String mobileNumber,
    required String countryCode,
    required String otp,
    required String newPassword,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _authService.resetPassword(
        mobileNumber: mobileNumber,
        countryCode: countryCode,
        otp: otp,
        newPassword: newPassword,
      );
      _isLoading = false;
      if (result['success'] != true) {
        _errorMessage = result['message'] as String? ?? 'Failed to reset password';
        notifyListeners();
        return false;
      }
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  /// Change password for the authenticated user
  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _authService.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      _isLoading = false;
      if (result['success'] != true) {
        _errorMessage = result['message'] as String? ?? 'Failed to change password';
        notifyListeners();
        return false;
      }
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  /// Called when device becomes inactive (logged in from another device).
  /// Clears tokens and notifies listeners to trigger navigation to login.
  Future<void> _handleDeviceInactive() async {
    _token = null;
    _refreshToken = null;
    _user = null;
    _apiService.setToken(null);
    await _clearAuthData();
    await RoleUtils.updateCachedRole(null);
    notifyListeners();
  }

  /// Force login: deactivate other devices and log in from this device.
  /// User must confirm password before other device is logged out.
  Future<bool> forceLogin({
    required String mobileNumber,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _authService.forceLogin(
        mobileNumber: mobileNumber,
        password: password,
        deviceId: _pendingDeviceId,
        androidId: _pendingAndroidId,
      );

      if (result['success'] == true) {
        _token = result['token'] as String;
        _refreshToken = result['refreshToken'] as String?;
        _user = UserModel.fromJson(result['user'] as Map<String, dynamic>);
        _deviceConflict = false;
        _pendingDeviceId = null;
        _pendingAndroidId = null;

        _apiService.setToken(_token);
        await _saveAuthData(_token!, _user!, refreshToken: _refreshToken);
        await RoleUtils.updateCachedRole(_user!.role);

        _isLoading = false;
        notifyListeners();
        return true;
      } else {
        _errorMessage = result['message'] as String? ?? 'Force login failed';
        _isLoading = false;
        notifyListeners();
        return false;
      }
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Clear device conflict state and pending device info.
  void clearDeviceConflict() {
    _deviceConflict = false;
    _pendingDeviceId = null;
    _pendingAndroidId = null;
    _errorMessage = null;
    notifyListeners();
  }

  /// Logout
  Future<void> logout() async {
    _token = null;
    _refreshToken = null;
    _user = null;
    _requiresLoginOtp = false;
    _pendingOtpCountryCode = null;
    _pendingOtpMobileNumber = null;
    _apiService.setToken(null);
    await _clearAuthData();
    await RoleUtils.updateCachedRole(null);
    notifyListeners();
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }
}
