import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/local/local_store.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/sync/sync_engine.dart';
import '../data/auth_repository.dart';
import '../data/social_sign_in.dart';
import '../domain/app_user.dart';

/// `AsyncValue<AppUser?>`: loading while restoring the session, null for a guest (no account).
/// Guests use the app fully on this phone; an account adds sync, backup and the online features.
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
      // offline at launch: carry on with the last known profile (the app works offline)
      if (e.code == ApiErrorCode.network) {
        final cached = _repo.cachedUser();
        if (cached != null) return cached;
        rethrow;
      }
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

  /// Returns false when a code was already sent within the last minute.
  Future<bool> resendVerification() => _repo.sendVerification();

  Future<void> verifyEmail(String code) async {
    state = AsyncData(await _repo.verifyEmail(code));
  }

  Future<void> forgotPassword(String email) => _repo.forgotPassword(email);

  Future<void> resetPassword({required String email, required String code, required String password}) async {
    state = AsyncData(await _repo.resetPassword(email: email, code: code, password: password));
  }

  Future<void> deleteAccount(String? password) async {
    await _repo.deleteAccount(password);
    await _forgetLocalData();
    state = const AsyncData(null);
  }

  /// Pushes what's still on the phone (best effort), then signs out and clears the phone,
  /// so the next person to use it starts fresh. An account that was never verified never synced,
  /// so its data stays on the phone and goes back to guest mode instead of being lost.
  Future<void> logout() async {
    final verified = state.valueOrNull?.emailVerified ?? false;
    if (verified) {
      try {
        await ref.read(syncEngineProvider).sync().timeout(const Duration(seconds: 8));
      } catch (_) {}
    }
    await _repo.logout();
    if (verified) {
      await _forgetLocalData();
    } else {
      await ref.read(localStoreProvider).setMeta(LocalStore.ownerKey, null);
    }
    state = const AsyncData(null);
  }

  Future<void> _forgetLocalData() async {
    await ref.read(localStoreProvider).clear();
  }
}

final authControllerProvider = AsyncNotifierProvider<AuthController, AppUser?>(AuthController.new);
