import 'package:flutter/foundation.dart';
import 'package:sendotp_flutter_sdk/sendotp_flutter_sdk.dart';

/// Service wrapper around the MSG91 SendOTP Flutter SDK.
///
/// Usage:
///   1. Call [initialize] once at startup or before first use.
///   2. Call [sendOtp] with the full phone number (e.g. "917585012345").
///   3. Call [verifyOtp] with the same identifier and the user-entered OTP.
///      (reqId is automatically tracked from the sendOtp response.)
class Msg91OtpService {
  // ── MSG91 credentials ──
  static const String _widgetId = '3664716e6457393138393133';
  static const String _authToken = '509550TgxMsbOhd69e240dcP1';

  static bool _initialized = false;

  /// The reqId returned by sendOTP — required for verifyOTP.
  static String? _lastReqId;

  /// Initialize the MSG91 widget. Safe to call multiple times.
  static void initialize() {
    if (_initialized) return;
    OTPWidget.initializeWidget(_widgetId, _authToken);
    _initialized = true;
    debugPrint('[MSG91] OTP Widget initialized');
  }

  /// Send OTP to [identifier].
  /// [identifier] should be country-code + number without '+', e.g. "917585012345".
  static Future<Map<String, dynamic>> sendOtp(String identifier) async {
    try {
      initialize(); // ensure initialized
      final data = {'identifier': identifier};
      final response = await OTPWidget.sendOTP(data);
      debugPrint('[MSG91] sendOTP response: $response');

      if (response != null && response['type'] == 'success') {
        // The 'message' field from a successful sendOTP is the reqId
        _lastReqId = response['message'] as String?;
        debugPrint('[MSG91] Stored reqId: $_lastReqId');
        return {'success': true, 'message': 'OTP sent successfully'};
      } else {
        final msg = response?['message'] ?? 'Failed to send OTP';
        return {'success': false, 'message': msg};
      }
    } catch (e) {
      debugPrint('[MSG91] sendOTP error: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Verify [otp] for [identifier].
  /// Uses the reqId stored from the last successful sendOtp call.
  static Future<Map<String, dynamic>> verifyOtp(String identifier, String otp) async {
    try {
      initialize(); // ensure initialized

      if (_lastReqId == null || _lastReqId!.isEmpty) {
        return {'success': false, 'message': 'Please send OTP first'};
      }

      final data = {
        'identifier': identifier,
        'otp': otp,
        'reqId': _lastReqId!,
      };
      final response = await OTPWidget.verifyOTP(data);
      debugPrint('[MSG91] verifyOTP response: $response');

      if (response != null && response['type'] == 'success') {
        _lastReqId = null; // Clear after successful verification
        return {'success': true, 'message': 'OTP verified successfully'};
      } else {
        final msg = response?['message'] ?? 'Invalid OTP';
        return {'success': false, 'message': msg};
      }
    } catch (e) {
      debugPrint('[MSG91] verifyOTP error: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Resend OTP — re-calls sendOTP and updates the stored reqId.
  static Future<Map<String, dynamic>> resendOtp(String identifier) async {
    return sendOtp(identifier);
  }

  /// Build the MSG91 identifier string from country code and mobile number.
  /// e.g. ("+91", "7585012345") → "917585012345"
  static String buildIdentifier(String countryCode, String mobileNumber) {
    // Strip the leading '+' from country code
    final code = countryCode.replaceAll('+', '');
    return '$code$mobileNumber';
  }
}