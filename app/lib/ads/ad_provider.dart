/// Rewarded ads behind one interface, so the ad network can change without
/// touching the screens. Only opt-in rewarded ads: the player starts each
/// one with a button. Rewards are granted by the server after the network
/// confirms the view (server-side verification), never by the app.
library;

import 'ad_platform_stub.dart'
    if (dart.library.io) 'admob_provider.dart'
    as platform;

enum AdOutcome {
  /// Watched to the end; the server gets its own confirmation.
  earned,

  /// Closed before the end.
  dismissed,

  /// Could not load or show (not counted against any limit).
  failed,
}

abstract class AdProvider {
  /// Ads can play on this device (phones; not the web preview).
  bool get supported;

  /// Shows one rewarded ad. [userId] goes to the network so its
  /// confirmation names the player.
  Future<AdOutcome> showRewarded({required String userId});
}

/// No ads on this platform (web preview, tests).
class NoAds implements AdProvider {
  const NoAds();

  @override
  bool get supported => false;

  @override
  Future<AdOutcome> showRewarded({required String userId}) async =>
      AdOutcome.failed;
}

/// The ad network for this platform.
AdProvider createAdProvider() => platform.createPlatformAds();
