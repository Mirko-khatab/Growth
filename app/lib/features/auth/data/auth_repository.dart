import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/device/device_timezone.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/preferences.dart';
import '../../../core/storage/token_storage.dart';
import '../domain/app_user.dart';
import 'social_sign_in.dart';

class AuthRepository {
  AuthRepository(this._api, this._tokens, this._prefs, {required String timezone}) : _timezone = timezone;

  final ApiClient _api;
  final TokenStorage _tokens;
  final SharedPreferences _prefs;
  final String _timezone;

  static const _cacheKey = 'auth.user';

  Future<bool> hasSession() async => await _tokens.read() != null;

  /// The last known profile, so a signed-in user can open the app offline.
  AppUser? cachedUser() {
    final raw = _prefs.getString(_cacheKey);
    if (raw == null) return null;
    try {
      return AppUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<AppUser> _remember(AppUser user) async {
    await _prefs.setString(_cacheKey, jsonEncode(user.toJson()));
    return user;
  }

  Future<AppUser> login({required String email, required String password}) =>
      _authenticate('/auth/login', {'email': email, 'password': password});

  Future<AppUser> register({
    required String email,
    required String password,
    required String displayName,
    required String locale,
  }) =>
      _authenticate('/auth/register', {
        'email': email,
        'password': password,
        'displayName': displayName,
        'locale': locale,
        'timezone': _timezone,
      });

  Future<AppUser> socialLogin(SocialCredential c, {required String locale}) => _authenticate('/auth/social', {
        'provider': c.provider.name,
        'idToken': c.idToken,
        if (c.displayName != null) 'displayName': c.displayName,
        'locale': locale,
        'timezone': _timezone,
      });

  Future<AppUser> me() async => _remember(AppUser.fromJson(await _api.get<Map<String, dynamic>>('/me')));

  /// Emails a new code. false = asked again within a minute (the previous code still works).
  Future<bool> sendVerification() async =>
      (await _api.post<Map<String, dynamic>>('/auth/verify-email/send'))['sent'] as bool? ?? false;

  Future<AppUser> verifyEmail(String code) async {
    final data = await _api.post<Map<String, dynamic>>('/auth/verify-email', body: {'code': code});
    return _remember(AppUser.fromJson(data['user'] as Map<String, dynamic>));
  }

  /// Always succeeds (the server never reveals whether an account exists).
  Future<void> forgotPassword(String email) => _api.post<void>('/auth/password/forgot', body: {'email': email});

  Future<AppUser> resetPassword({required String email, required String code, required String password}) =>
      _authenticate('/auth/password/reset', {'email': email, 'code': code, 'password': password});

  /// Permanently deletes the account and everything in it on the server, then forgets the session.
  /// [password] is null for Google / Apple-only accounts.
  Future<void> deleteAccount(String? password) async {
    await _api.post<void>('/auth/delete-account', body: {if (password != null) 'password': password});
    await _tokens.clear();
    await _prefs.remove(_cacheKey);
  }

  Future<void> logout() async {
    final tokens = await _tokens.read();
    await _tokens.clear();
    await _prefs.remove(_cacheKey);
    try {
      await SocialSignIn.signOut();
    } catch (_) {}
    if (tokens != null) {
      // best effort — local sign-out must succeed even offline
      try {
        await _api.post<void>('/auth/logout', body: {'refreshToken': tokens.refreshToken});
      } catch (_) {}
    }
  }

  Future<AppUser> _authenticate(String path, Map<String, dynamic> body) async {
    final data = await _api.post<Map<String, dynamic>>(path, body: body);
    await _tokens.write(AuthTokens.fromJson(data));
    return _remember(AppUser.fromJson(data['user'] as Map<String, dynamic>));
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(
    ref.watch(apiClientProvider),
    ref.watch(tokenStorageProvider),
    ref.watch(sharedPreferencesProvider),
    timezone: ref.watch(deviceTimezoneProvider),
  ),
);
