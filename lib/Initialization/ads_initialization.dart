import 'package:horseandriderscompanion/Utilities/app_logger.dart';

/// Mobile ads are intentionally disabled for v1 (no advertising SDK is
/// bundled or initialized). Kept as a lightweight hook so monetization can be
/// deliberately added in a future release.
class AdsInitialization {
  static Future<void> initializeAds() async {
    AppLogger.debug(
      LogCategory.ads,
      'Mobile ads disabled for v1 release; skipping initialization',
    );
  }
}
