import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:horseandriderscompanion/MainPages/SkillTreeV2/sport_lenses/sport_lens_models.dart';

class SportLensRepository {
  const SportLensRepository({this.bundle});

  static const String assetPath = 'assets/sport_lenses.json';

  final AssetBundle? bundle;

  static SportLensRegistry? _cached;

  static SportLensRegistry? get cachedRegistry => _cached;

  static void resetCacheForTest() {
    _cached = null;
  }

  Future<SportLensRegistry> load() async {
    if (bundle == null && _cached != null) return _cached!;
    final raw = await (bundle ?? rootBundle).loadString(assetPath);
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final registry = SportLensRegistry.fromJson(decoded);
    if (bundle == null) {
      _cached = registry;
    }
    return registry;
  }
}
