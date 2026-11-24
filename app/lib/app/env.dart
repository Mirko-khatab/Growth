import 'dart:io' show Platform;

/// Build-time configuration. Override with:
///   flutter run --dart-define=API_URL=https://api.example.com
abstract final class Env {
  static const _apiUrl = String.fromEnvironment('API_URL');

  /// RevenueCat public SDK keys (App Store / Google Play). Empty = store billing hidden.
  static const revenueCatAndroidKey = String.fromEnvironment('REVENUECAT_ANDROID_KEY');
  static const revenueCatIosKey = String.fromEnvironment('REVENUECAT_IOS_KEY');

  /// Android emulators reach the host machine through 10.0.2.2; iOS simulators use localhost.
  static String get apiUrl {
    if (_apiUrl.isNotEmpty) return _apiUrl;
    return Platform.isAndroid ? 'http://10.0.2.2:4000' : 'http://localhost:4000';
  }
}
