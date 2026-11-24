import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../../app/env.dart';
import '../../../core/network/api_client.dart';

enum SocialProvider { google, apple }

/// What the app sends to POST /auth/social. The server verifies [idToken] with Google / Apple.
typedef SocialCredential = ({SocialProvider provider, String idToken, String? displayName});

/// Native Google / Apple sign-in. Each method returns null when the user closes the sheet.
abstract final class SocialSignIn {
  static bool _googleReady = false;

  /// Google needs the Web client id (as the token audience) on Android, plus the iOS client id on iOS.
  static bool get googleConfigured =>
      Env.googleServerClientId.isNotEmpty && (!Platform.isIOS || Env.googleIosClientId.isNotEmpty);

  static Future<SocialCredential?> google() async {
    final google = GoogleSignIn.instance;
    if (!_googleReady) {
      await google.initialize(
        serverClientId: Env.googleServerClientId,
        clientId: Platform.isIOS ? Env.googleIosClientId : null,
      );
      _googleReady = true;
    }
    try {
      final account = await google.authenticate();
      final token = account.authentication.idToken;
      if (token == null) return null;
      return (provider: SocialProvider.google, idToken: token, displayName: account.displayName);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  static Future<SocialCredential?> apple() async {
    try {
      final c = await SignInWithApple.getAppleIDCredential(
        scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName],
      );
      final token = c.identityToken;
      if (token == null) return null;
      // Apple shares the name only on the very first sign-in
      final name = [c.givenName, c.familyName].whereType<String>().join(' ').trim();
      return (provider: SocialProvider.apple, idToken: token, displayName: name.isEmpty ? null : name);
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return null;
      rethrow;
    }
  }

  /// So the account picker shows again after logging out.
  static Future<void> signOut() async {
    if (_googleReady) await GoogleSignIn.instance.signOut();
  }
}

/// Buttons to show: enabled on the server, configured in this build, and supported on this platform.
final socialProvidersProvider = FutureProvider<List<SocialProvider>>((ref) async {
  final List<dynamic> enabled;
  try {
    enabled = await ref.watch(apiClientProvider).get<List<dynamic>>('/auth/providers');
  } catch (_) {
    return const []; // offline: email sign-in still works
  }
  return [
    if (enabled.contains('google') && SocialSignIn.googleConfigured && (Platform.isAndroid || Platform.isIOS))
      SocialProvider.google,
    if (enabled.contains('apple') && Platform.isIOS) SocialProvider.apple,
  ];
});
