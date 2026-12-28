import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

enum AdWatchOutcome { rewarded, dismissed, notReady, unavailable }

/// Manages Google UMP consent and AdMob Rewarded Video ads.
/// Uses official Google test unit IDs outside release builds to prevent
/// accidental invalid-traffic policy violations during development.
class RewardedAdService extends ChangeNotifier {
  RewardedAdService._();
  static final RewardedAdService instance = RewardedAdService._();

  static const String androidAppId =
      'ca-app-pub-8829471655532898~5379229730';
  static const String iosAppId =
      'ca-app-pub-8829471655532898~4464373359';

  static const String _prodAndroidRewardedUnitId = String.fromEnvironment(
    'ADMOB_REWARDED_ANDROID',
    defaultValue: 'ca-app-pub-8829471655532898/3683004686',
  );
  static const String _prodIosRewardedUnitId = String.fromEnvironment(
    'ADMOB_REWARDED_IOS',
    defaultValue: 'ca-app-pub-8829471655532898/2086668204',
  );

  // Official Google AdMob Rewarded test ad unit IDs for debug/profile builds.
  static const String _testAndroidRewardedUnitId =
      'ca-app-pub-3940256099942544/5224354917';
  static const String _testIosRewardedUnitId =
      'ca-app-pub-3940256099942544/1712485313';

  RewardedAd? _rewardedAd;
  bool _initialized = false;
  bool _sdkReady = false;
  bool _loading = false;
  bool _showing = false;
  bool _privacyOptionsRequired = false;

  bool get isReady => _rewardedAd != null;
  bool get isLoading => _loading;
  bool get privacyOptionsRequired => _privacyOptionsRequired;

  bool get isSupportedPlatform {
    if (kIsWeb) return false;
    if (defaultTargetPlatform == TargetPlatform.android) return true;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return !kReleaseMode || _prodIosRewardedUnitId.isNotEmpty;
    }
    return false;
  }

  String get _adUnitId {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return kReleaseMode
          ? _prodAndroidRewardedUnitId
          : _testAndroidRewardedUnitId;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return kReleaseMode ? _prodIosRewardedUnitId : _testIosRewardedUnitId;
    }
    return '';
  }

  Future<void> init() async {
    if (_initialized || !isSupportedPlatform) return;
    _initialized = true;
    try {
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () {
          ConsentForm.loadAndShowConsentFormIfRequired((_) async {
            await _refreshPrivacyOptionsRequirement();
            await _bootSdkIfPermitted();
          });
        },
        (_) async {
          await _bootSdkIfPermitted();
        },
      );
    } on MissingPluginException {
      // Safe no-op under headless widget tests.
    } catch (_) {}
  }

  Future<void> _refreshPrivacyOptionsRequirement() async {
    try {
      final status = await ConsentInformation.instance
          .getPrivacyOptionsRequirementStatus();
      final required = status == PrivacyOptionsRequirementStatus.required;
      if (_privacyOptionsRequired != required) {
        _privacyOptionsRequired = required;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _bootSdkIfPermitted() async {
    try {
      final canRequest = await ConsentInformation.instance.canRequestAds();
      if (!canRequest) return;
      if (!_sdkReady) {
        await MobileAds.instance.initialize();
        _sdkReady = true;
      }
      preload();
    } catch (_) {}
  }

  Future<void> showPrivacyOptionsForm() async {
    if (!isSupportedPlatform) return;
    final completer = Completer<void>();
    try {
      ConsentForm.showPrivacyOptionsForm((_) async {
        await _refreshPrivacyOptionsRequirement();
        await _bootSdkIfPermitted();
        if (!completer.isCompleted) completer.complete();
      });
    } catch (_) {
      if (!completer.isCompleted) completer.complete();
    }
    return completer.future;
  }

  void preload() {
    if (!isSupportedPlatform || !_sdkReady || _loading || _rewardedAd != null) {
      return;
    }
    final unitId = _adUnitId;
    if (unitId.isEmpty) return;

    _loading = true;
    notifyListeners();
    try {
      RewardedAd.load(
        adUnitId: unitId,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (RewardedAd ad) {
            _rewardedAd = ad;
            _loading = false;
            notifyListeners();
          },
          onAdFailedToLoad: (LoadAdError _) {
            _rewardedAd = null;
            _loading = false;
            notifyListeners();
          },
        ),
      );
    } catch (_) {
      _loading = false;
      notifyListeners();
    }
  }

  Future<RewardedAd?> _waitForAd({
    Duration timeout = const Duration(seconds: 6),
  }) async {
    if (_rewardedAd != null) return _rewardedAd;
    if (!_sdkReady) {
      await _bootSdkIfPermitted();
    }
    if (!_sdkReady) return null;

    if (!_loading) preload();
    final deadline = DateTime.now().add(timeout);
    while (_loading && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    return _rewardedAd;
  }

  Future<AdWatchOutcome> showForReward() async {
    if (!isSupportedPlatform) return AdWatchOutcome.unavailable;
    if (_showing) return AdWatchOutcome.notReady;

    final ad = await _waitForAd();
    if (ad == null) {
      preload();
      return AdWatchOutcome.notReady;
    }

    _rewardedAd = null;
    _showing = true;
    notifyListeners();

    final completer = Completer<AdWatchOutcome>();
    var earned = false;

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (RewardedAd displayedAd) {
        displayedAd.dispose();
        _showing = false;
        preload();
        if (!completer.isCompleted) {
          completer.complete(
            earned ? AdWatchOutcome.rewarded : AdWatchOutcome.dismissed,
          );
        }
      },
      onAdFailedToShowFullScreenContent: (RewardedAd displayedAd, AdError _) {
        displayedAd.dispose();
        _showing = false;
        preload();
        if (!completer.isCompleted) {
          completer.complete(AdWatchOutcome.notReady);
        }
      },
    );

    try {
      await ad.show(
        onUserEarnedReward: (AdWithoutView _, RewardItem _) {
          earned = true;
        },
      );
    } catch (_) {
      ad.dispose();
      _showing = false;
      preload();
      if (!completer.isCompleted) {
        completer.complete(AdWatchOutcome.notReady);
      }
    }

    return completer.future;
  }
}
