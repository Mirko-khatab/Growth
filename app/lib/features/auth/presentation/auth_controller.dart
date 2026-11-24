import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../data/auth_repository.dart';
import '../data/social_sign_in.dart';
import '../domain/app_user.dart';

/// `AsyncValue<AppUser?>`: loading while restoring the session, null when signed out.
/// Login / register don't flip the state to loading (screens show their own spinner),
/// so the router doesn't bounce to the splash screen mid-form.
class AuthController extends AsyncNotifier<AppUser?> {
  AuthRepository get _repo => ref.read(authRepositoryProvider);

  @override
  Future<AppUser?> build() async {
    ref.listen(sessionExpiredProvider, (_, __) => state = const AsyncData(null));

    if (!await _repo.hasSession()) return null;
    try {
      return await _repo.me();
    } on ApiException catch (e) {
      // offline at launch: keep the tokens and surface the error so the splash can offer a retry
      if (e.code == ApiErrorCode.network) rethrow;
      await _repo.logout();
      return null;
    }
  }

  Future<void> login(String email, String password) async {
    state = AsyncData(await _repo.login(email: email, password: password));
  }

  Future<void> register({
    required String email,
    required String password,
    required String displayName,
    required String locale,
  }) async {
    state = AsyncData(
      await _repo.register(email: email, password: password, displayName: displayName, locale: locale),
    );
  }

  Future<void> socialLogin(SocialCredential credential, {required String locale}) async {
    state = AsyncData(await _repo.socialLogin(credential, locale: locale));
  }

  Future<void> deleteAccount(String? password) async {
    await _repo.deleteAccount(password);
    state = const AsyncData(null);
  }

  Future<void> logout() async {
    await _repo.logout();
    state = const AsyncData(null);
  }
}

final authControllerProvider = AsyncNotifierProvider<AuthController, AppUser?>(AuthController.new);
