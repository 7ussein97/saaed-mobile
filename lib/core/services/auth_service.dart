import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../data/models/models.dart';
import 'api_service.dart';

/// Result of an OTP verification.
class VerifyResult {
  final bool verified;
  final bool hasProviderProfile;
  final ServiceProviderModel? provider;

  VerifyResult({
    required this.verified,
    required this.hasProviderProfile,
    this.provider,
  });
}

/// App roles a logged-in user can act as.
enum AppRole { requester, provider }

/// Owns authentication state. Identity is the **phone number** — everyone logs
/// in once via OTP and the JWT is persisted, so the app opens straight to the
/// last-used role instead of the login screen (login only returns when the
/// token expires). A user may optionally have a provider profile.
class AuthService extends ChangeNotifier {
  static const _tokenKey = 'saaed_jwt';
  static const _roleKey = 'saaed_role';
  static const _phoneKey = 'saaed_phone';
  static const _providerIdKey = 'saaed_provider_id';
  static const _hasProviderKey = 'saaed_has_provider';

  /// Written by the requester home screen (resume banner) — cleared on logout
  /// so a stale active-request marker can't survive into the next session.
  static const _activeRequestKey = 'saaed_active_request';

  final ApiService _api;
  final FlutterSecureStorage _storage;

  AuthService({
    required ApiService api,
    FlutterSecureStorage? storage,
  })  : _api = api,
        _storage = storage ?? const FlutterSecureStorage();

  String? _token;
  String? _phone;
  ServiceProviderModel? _provider;
  AppRole? _lastRole;
  bool _isRestoring = true;

  // Cached identity so a launch with NO connectivity still routes correctly
  // (the full provider profile is re-fetched once the network is back).
  int? _cachedProviderId;
  bool _cachedHasProvider = false;

  String? get token => _token;
  String? get phone => _phone;
  ServiceProviderModel? get provider => _provider;
  AppRole? get lastRole => _lastRole;
  int? get providerId =>
      _provider != null ? int.tryParse(_provider!.id) : _cachedProviderId;
  bool get isLoggedIn => _token != null;
  bool get hasProviderProfile =>
      _provider != null || (_cachedHasProvider && _cachedProviderId != null);
  bool get isRestoring => _isRestoring;

  /// Called once on app start. Loads the stored token + role and validates the
  /// token against the backend (`/auth/me`). Stays logged in if valid.
  Future<void> restore() async {
    _isRestoring = true;
    notifyListeners();
    try {
      _lastRole = _roleFromString(await _storage.read(key: _roleKey));
      final stored = await _storage.read(key: _tokenKey);
      if (stored != null && stored.isNotEmpty) {
        _token = stored;
        _api.authToken = stored;

        // Load cached identity up front so even an offline launch can route to
        // the right dashboard.
        _phone = await _storage.read(key: _phoneKey);
        _cachedProviderId =
            int.tryParse(await _storage.read(key: _providerIdKey) ?? '');
        _cachedHasProvider =
            (await _storage.read(key: _hasProviderKey)) == 'true';

        try {
          // Sliding session: re-issue a fresh token on every open so an active
          // user effectively stays logged in indefinitely.
          final me = await _api.refreshToken();
          if (me != null) {
            _phone = (me['phone'] as String?) ?? _phone;
            _provider = me['provider'] as ServiceProviderModel?;
            final newToken = me['token'] as String?;
            if (newToken != null && newToken.isNotEmpty) {
              _token = newToken;
              _api.authToken = newToken;
              await _storage.write(key: _tokenKey, value: newToken);
            }
            await _persistIdentity();
          } else {
            // Definitive 401 → token is invalid/expired → log out.
            await _clear();
            await _storage.delete(key: _roleKey);
            _lastRole = null;
          }
        } catch (e) {
          // Network/transient error: KEEP the stored session + cached identity
          // so the user stays logged in and lands on their dashboard offline.
          debugPrint('Auth restore offline — keeping cached session: $e');
        }
      }
    } catch (e) {
      debugPrint('Auth restore error: $e');
    } finally {
      _isRestoring = false;
      notifyListeners();
    }
  }

  /// Persist the identity (phone + provider info) so offline launches route.
  Future<void> _persistIdentity() async {
    _cachedHasProvider = _provider != null;
    _cachedProviderId =
        _provider != null ? int.tryParse(_provider!.id) : _cachedProviderId;
    if (_phone != null) await _storage.write(key: _phoneKey, value: _phone);
    await _storage.write(
        key: _hasProviderKey, value: _cachedHasProvider.toString());
    if (_cachedProviderId != null) {
      await _storage.write(
          key: _providerIdKey, value: _cachedProviderId.toString());
    }
  }

  Future<String?> sendOtp(String phoneNumber) => _api.sendOtp(phoneNumber);

  /// Verify the OTP. On success persists the token + identity for ANY phone.
  Future<VerifyResult> verifyOtp(String phoneNumber, String code) async {
    final result = await _api.verifyOtp(phoneNumber, code);
    final verified = result['verified'] == true;
    final token = result['token'] as String?;
    final provider = result['provider'] as ServiceProviderModel?;
    final phone = result['phone'] as String? ?? phoneNumber;

    if (verified && token != null) {
      await _persist(token, phone, provider);
    }

    return VerifyResult(
      verified: verified,
      hasProviderProfile: result['hasProviderProfile'] == true,
      provider: provider,
    );
  }

  /// Called after a provider completes their profile (register endpoint returns
  /// a fresh token via [ApiService.authToken] that now carries providerId).
  Future<void> completeRegistration(ServiceProviderModel provider) async {
    final token = _api.authToken;
    if (token != null) {
      await _persist(token, _phone ?? provider.phoneNumber, provider);
    }
    await setRole(AppRole.provider);
  }

  /// Remember the role the user chose so the next launch lands there directly.
  Future<void> setRole(AppRole role) async {
    _lastRole = role;
    await _storage.write(key: _roleKey, value: role.name);
    notifyListeners();
  }

  Future<void> _persist(
      String token, String? phone, ServiceProviderModel? provider) async {
    _token = token;
    _phone = phone;
    _provider = provider;
    _api.authToken = token;
    await _storage.write(key: _tokenKey, value: token);
    await _persistIdentity();
    notifyListeners();
  }

  Future<void> logout() async {
    await _clear();
    await _storage.delete(key: _roleKey);
    await _storage.delete(key: _activeRequestKey);
    _lastRole = null;
    notifyListeners();
  }

  Future<void> _clear() async {
    _token = null;
    _phone = null;
    _provider = null;
    _api.authToken = null;
    _cachedProviderId = null;
    _cachedHasProvider = false;
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _phoneKey);
    await _storage.delete(key: _providerIdKey);
    await _storage.delete(key: _hasProviderKey);
  }

  AppRole? _roleFromString(String? s) {
    if (s == AppRole.requester.name) return AppRole.requester;
    if (s == AppRole.provider.name) return AppRole.provider;
    return null;
  }
}
