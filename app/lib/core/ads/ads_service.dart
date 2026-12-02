import 'dart:async';
import 'dart:io' show Platform;

import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Rewarded ad units. Google's official TEST units until the real AdMob ids are passed at build time:
///   --dart-define=ADMOB_REWARDED_IOS=ca-app-pub-xxx/yyy --dart-define=ADMOB_REWARDED_ANDROID=ca-app-pub-xxx/zzz
abstract final class AdUnits {
  static const _iosTest = 'ca-app-pub-3940256099942544/1712485313';
  static const _androidTest = 'ca-app-pub-3940256099942544/5224354917';

  static const _ios = String.fromEnvironment('ADMOB_REWARDED_IOS', defaultValue: _iosTest);
  static const _android = String.fromEnvironment('ADMOB_REWARDED_ANDROID', defaultValue: _androidTest);

  static String get rewarded => Platform.isIOS ? _ios : _android;

  static bool get usingTestAds => rewarded == _iosTest || rewarded == _androidTest;
}

enum RewardOutcome {
  /// watched to the end
  earned,

  /// closed early
  notFinished,

  /// nothing to show (offline, no fill, ads not allowed) — the caller lets the user through
  unavailable,
}

/// Google Mobile Ads with the privacy steps stores and regulators require:
/// the UMP consent form (EEA / UK / Switzerland) first, then Apple's tracking prompt, then ads.
/// Only started for users without Premium; one rewarded ad is kept preloaded so it shows instantly.
class AdsService {
  bool _started = false;
  Future<void>? _starting;
  RewardedAd? _ready;
  bool _loading = false;

  Future<void> start() => _starting ??= _start();

  Future<void> _start() async {
    if (_started || kIsWeb || !(Platform.isIOS || Platform.isAndroid)) return;
    try {
      await _gatherConsent();
      if (Platform.isIOS && await AppTrackingTransparency.trackingAuthorizationStatus == TrackingStatus.notDetermined) {
        // without permission ads still run, just non-personalized (and pay less)
        await AppTrackingTransparency.requestTrackingAuthorization();
      }
      if (!await ConsentInformation.instance.canRequestAds()) return;
      await MobileAds.instance.initialize();
      _started = true;
      _preload();
    } catch (e) {
      debugPrint('ads: start failed: $e');
    } finally {
      _starting = null;
    }
  }

  Future<void> _gatherConsent() {
    final done = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () => ConsentForm.loadAndShowConsentFormIfRequired((_) {
        if (!done.isCompleted) done.complete();
      }),
      (_) {
        if (!done.isCompleted) done.complete();
      },
    );
    return done.future.timeout(const Duration(seconds: 15), onTimeout: () {});
  }

  /// Users in regions with a consent requirement must be able to change their choice later (Me screen).
  Future<bool> privacyOptionsRequired() async =>
      await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() == PrivacyOptionsRequirementStatus.required;

  Future<void> showPrivacyOptions() => ConsentForm.showPrivacyOptionsForm((_) {});

  void _preload() {
    if (!_started || _ready != null || _loading) return;
    _loading = true;
    RewardedAd.load(
      adUnitId: AdUnits.rewarded,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _ready = ad;
          _loading = false;
        },
        onAdFailedToLoad: (e) {
          debugPrint('ads: load failed: ${e.message}');
          _loading = false;
        },
      ),
    );
  }

  /// Shows a rewarded video (loading one first if needed, up to a few seconds).
  Future<RewardOutcome> showRewarded() async {
    await start();
    if (!_started) return RewardOutcome.unavailable;
    _preload();
    for (var i = 0; i < 16 && _ready == null; i++) {
      if (!_loading) _preload();
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    final ad = _ready;
    if (ad == null) return RewardOutcome.unavailable;
    _ready = null;

    final result = Completer<RewardOutcome>();
    var earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _preload();
        if (!result.isCompleted) result.complete(earned ? RewardOutcome.earned : RewardOutcome.notFinished);
      },
      onAdFailedToShowFullScreenContent: (ad, e) {
        ad.dispose();
        _preload();
        if (!result.isCompleted) result.complete(RewardOutcome.unavailable);
      },
    );
    await ad.show(onUserEarnedReward: (_, __) => earned = true);
    return result.future;
  }
}

final adsServiceProvider = Provider<AdsService>((ref) => AdsService());
