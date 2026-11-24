import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/storage/token_storage.dart';
import '../domain/app_user.dart';
import 'social_sign_in.dart';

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

  Future<AppUser> socialLogin(SocialCredential c, {required String locale}) => _authenticate('/auth/social', {
        'provider': c.provider.name,
        'idToken': c.idToken,
        if (c.displayName != null) 'displayName': c.displayName,
        'locale': locale,
      });

  Future<AppUser> me() async => AppUser.fromJson(await _api.get<Map<String, dynamic>>('/me'));

  /// Permanently deletes the account and everything in it on the server, then forgets the session.
  /// [password] is null for Google / Apple-only accounts.
  Future<void> deleteAccount(String? password) async {
    await _api.post<void>('/auth/delete-account', body: {if (password != null) 'password': password});
    await _tokens.clear();
  }

  Future<void> logout() async {
    final tokens = await _tokens.read();
    await _tokens.clear();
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
    return AppUser.fromJson(data['user'] as Map<String, dynamic>);
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(apiClientProvider), ref.watch(tokenStorageProvider)),
);
