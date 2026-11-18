import 'dart:async';
import 'dart:io' show Platform;

import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_provider.dart';

/// Rewarded ad units from config/*.json; Google's public test units until
/// the owner's AdMob units are set.
const _androidUnit = String.fromEnvironment(
  'ADMOB_REWARDED_ANDROID',
  defaultValue: 'ca-app-pub-3940256099942544/5224354917',
);
const _iosUnit = String.fromEnvironment(
  'ADMOB_REWARDED_IOS',
  defaultValue: 'ca-app-pub-3940256099942544/1712485313',
);

AdProvider createPlatformAds() =>
    (Platform.isAndroid || Platform.isIOS) ? AdMobAds() : const NoAds();

/// Google AdMob. Asks for ad consent (Google's consent form, where the law
/// requires it) before the first ad.
class AdMobAds implements AdProvider {
  bool _started = false;

  @override
  bool get supported => true;

  Future<void> _start() async {
    if (_started) return;
    final consent = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () => ConsentForm.loadAndShowConsentFormIfRequired(
        (_) => consent.complete(),
      ),
      (_) => consent.complete(),
    );
    await consent.future;
    await MobileAds.instance.initialize();
    _started = true;
  }

  @override
  Future<AdOutcome> showRewarded({required String userId}) async {
    try {
      await _start();
      if (!await ConsentInformation.instance.canRequestAds()) {
        return AdOutcome.failed;
      }
      final loaded = Completer<RewardedAd?>();
      await RewardedAd.load(
        adUnitId: Platform.isIOS ? _iosUnit : _androidUnit,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: loaded.complete,
          onAdFailedToLoad: (_) => loaded.complete(null),
        ),
      );
      final ad = await loaded.future.timeout(
        const Duration(seconds: 20),
        onTimeout: () => null,
      );
      if (ad == null) return AdOutcome.failed;
      await ad.setServerSideOptions(
        ServerSideVerificationOptions(userId: userId),
      );
      var earned = false;
      final closed = Completer<bool>();
      ad.fullScreenContentCallback = FullScreenContentCallback(
        onAdDismissedFullScreenContent: (a) {
          a.dispose();
          if (!closed.isCompleted) closed.complete(true);
        },
        onAdFailedToShowFullScreenContent: (a, _) {
          a.dispose();
          if (!closed.isCompleted) closed.complete(false);
        },
      );
      await ad.show(onUserEarnedReward: (_, _) => earned = true);
      final shown = await closed.future;
      if (!shown) return AdOutcome.failed;
      return earned ? AdOutcome.earned : AdOutcome.dismissed;
    } catch (_) {
      return AdOutcome.failed;
    }
  }
}
