import 'dart:io';
import 'package:device_info_plus/device_info_plus.dart';

class DeviceService {
  static final DeviceService _instance = DeviceService._internal();
  factory DeviceService() => _instance;
  DeviceService._internal();

  /// Get stable device identifiers for the platform.
  /// Returns a map with 'device_id' and 'android_id' (nullable on iOS).
  Future<Map<String, String?>> getDeviceIdentifiers() async {
    final info = DeviceInfoPlugin();

    if (Platform.isAndroid) {
      final android = await info.androidInfo;
      return {
        'device_id': android.id,       // Build.ID (stable hardware identifier)
        'android_id': android.id,      // Same as device_id for our purposes
      };
    } else if (Platform.isIOS) {
      final ios = await info.iosInfo;
      return {
        'device_id': ios.identifierForVendor,  // Unique per app/vendor
        'android_id': null,                     // Not applicable on iOS
      };
    }

    return {'device_id': null, 'android_id': null};
  }
}
