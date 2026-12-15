import 'package:flutter/widgets.dart';

/// Exposes whether the active navigation shell places top-level destinations
/// in the persistent desktop top navigation bar rather than a bottom bar.
///
/// Standalone routes outside `NavigationView` default to `false` so they keep
/// their own `ThemedAppBar`.
class NavigationShellScope extends InheritedWidget {
  const NavigationShellScope({
    super.key,
    required this.usesTopNavigation,
    required super.child,
  });

  final bool usesTopNavigation;

  static bool usesTopNavigationOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<NavigationShellScope>();
    return scope?.usesTopNavigation ?? false;
  }

  @override
  bool updateShouldNotify(covariant NavigationShellScope oldWidget) =>
      usesTopNavigation != oldWidget.usesTopNavigation;
}
