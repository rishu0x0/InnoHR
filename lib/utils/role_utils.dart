import '../services/secure_storage_service.dart';
import 'constants.dart';

class RoleUtils {
  RoleUtils._();

  static final SecureStorageService _secureStorage = SecureStorageService();
  static String? _cachedRole;

  static String normalizeRole(String? role) {
    if (role == null) {
      return 'worker';
    }
    final sanitized = role.trim().toLowerCase();
    return Constants.allowedRoles.contains(sanitized) ? sanitized : 'worker';
  }

  /// Initialize and cache the user's role from storage
  static Future<void> initialize() async {
    final storedRole = await _secureStorage.readRole();
    _cachedRole = normalizeRole(storedRole);
  }

  /// Update the cached role (call this after login/logout)
  static Future<void> updateCachedRole(String? role) async {
    _cachedRole = normalizeRole(role);
  }

  /// Get the current user's role synchronously (returns cached value)
  /// Returns 'worker' if role hasn't been initialized yet
  static String getUserRole() {
    return _cachedRole ?? 'worker';
  }

  static Future<String> _getStoredRole() async {
    final storedRole = await _secureStorage.readRole();
    _cachedRole = normalizeRole(storedRole);
    return _cachedRole!;
  }

  static Future<bool> isWorker() async {
    final role = await _getStoredRole();
    return role == 'worker';
  }

  static Future<bool> isSiteCoordinator() async {
    final role = await _getStoredRole();
    return role == 'site_coordinator';
  }

  static Future<bool> isAdmin() async {
    final role = await _getStoredRole();
    return role == 'admin';
  }

  // ─── Engineering hierarchy role checks ───

  static Future<bool> isSE() async {
    final role = await _getStoredRole();
    return role == 'se';
  }

  static Future<bool> isEE() async {
    final role = await _getStoredRole();
    return role == 'ee';
  }

  static Future<bool> isDEE() async {
    final role = await _getStoredRole();
    return role == 'dee';
  }

  static Future<bool> isAE() async {
    final role = await _getStoredRole();
    return role == 'ae';
  }

  /// Check if the user has any engineering role
  static bool isEngineeringRole([String? role]) {
    final r = role ?? _cachedRole ?? 'worker';
    return Constants.engineeringDesignations.contains(r);
  }

  /// Get display label for a role
  static String getRoleDisplayLabel([String? role]) {
    final r = role ?? _cachedRole ?? 'worker';
    if (Constants.designationLabels.containsKey(r)) {
      return Constants.designationLabels[r]!;
    }
    switch (r) {
      case 'worker':
        return 'Contractor';
      case 'site_coordinator':
        return 'Site Coordinator';
      case 'admin':
        return 'Administrator';
      default:
        return r.toUpperCase();
    }
  }
}
