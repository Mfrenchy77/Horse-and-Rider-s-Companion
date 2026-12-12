import 'package:flutter/material.dart';

abstract final class ClassicBlueGray {
  static const chromeStart = Color(0xFF5B7684);
  static const chromeEnd = Color(0xFF405B69);
  static const bottomNavStart = Color(0xFF3A5462);
  static const bottomNavEnd = Color(0xFF263D49);
  static const bottomNavSelectedLabel = Colors.white;
  static const bottomNavUnselected = Color(0xFFE4EEF2);
  static const canvas = Color(0xFFD2E1EB);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceLow = Color(0xFFF6FAFC);
  static const surfaceHigh = Color(0xFFECF3F8);
  static const surfaceHighest = Color(0xFFDFEAEF);
  static const ink = Color(0xFF203B42);
  static const muted = Color(0xFF486368);
  static const outline = Color(0xFF9EB5C2);
  static const coral = Color(0xFFA64636);
  static const selected = Color(0xFFF4D9D2);
  static const selectedInk = Color(0xFF7A3025);
  static const gold = Color(0xFFEAD3A1);
  static const goldInk = Color(0xFF624813);

  static const appBar = LinearGradient(colors: [chromeStart, chromeEnd]);
  static const bottomNav = LinearGradient(
    colors: [bottomNavStart, bottomNavEnd],
  );
  static const rail = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [chromeStart, chromeEnd],
  );
  static const background = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [canvas, Color(0xFFBFD3E0), Color(0xFFAEC6D6)],
    stops: [0, .56, 1],
  );
  static const card = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [surface, surfaceLow, surfaceHigh],
    stops: [0, .52, 1],
  );
}
