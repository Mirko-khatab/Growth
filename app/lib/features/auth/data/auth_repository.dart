import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/storage/token_storage.dart';
import '../domain/app_user.dart';

class AuthRepository {
  AuthRepository(this._api, this._tokens);

  final ApiClient _api;
  final TokenStorage _tokens;

  Future<bool> hasSession() async => await _tokens.read() != null;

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
      });

  Future<AppUser> me() async => AppUser.fromJson(await _api.get<Map<String, dynamic>>('/me'));

  /// Permanently deletes the account and everything in it on the server, then forgets the session.
  Future<void> deleteAccount(String password) async {
    await _api.post<void>('/auth/delete-account', body: {'password': password});
    await _tokens.clear();
  }

  Future<void> logout() async {
    final tokens = await _tokens.read();
    await _tokens.clear();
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
    return AppUser.fromJson(data['user'] as Map<String, dynamic>);
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(apiClientProvider), ref.watch(tokenStorageProvider)),
);
