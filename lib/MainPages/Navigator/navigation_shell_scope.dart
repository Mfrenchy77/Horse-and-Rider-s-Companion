import 'package:flutter/widgets.dart';

typedef ShellBackHandler = bool Function();

/// Coordinates optional branch-level leading-slot overrides (such as a local
/// back-history handler or Profile drawer toggle) with the desktop top bar.
class ShellTopBarController extends ChangeNotifier {
  final List<(Object token, ShellBackHandler handler)> _backHandlers = [];
  VoidCallback? _drawerToggle;
  Object? _drawerToken;

  bool get hasDrawerToggle => _drawerToggle != null;

  void registerBackHandler(Object token, ShellBackHandler handler) {
    _backHandlers.removeWhere((entry) => identical(entry.$1, token));
    _backHandlers.add((token, handler));
  }

  void unregisterBackHandler(Object token) {
    _backHandlers.removeWhere((entry) => identical(entry.$1, token));
  }

  bool handleBack() {
    for (var i = _backHandlers.length - 1; i >= 0; i--) {
      if (_backHandlers[i].$2()) {
        return true;
      }
    }
    return false;
  }

  void registerDrawerToggle(Object token, VoidCallback onToggle) {
    _drawerToken = token;
    _drawerToggle = onToggle;
    notifyListeners();
  }

  void unregisterDrawerToggle(Object token) {
    if (identical(_drawerToken, token)) {
      _drawerToken = null;
      _drawerToggle = null;
      notifyListeners();
    }
  }

  void toggleDrawer() {
    _drawerToggle?.call();
  }
}

/// Exposes whether the active navigation shell places top-level destinations
/// in the persistent desktop top navigation bar rather than a bottom bar.
///
/// Standalone routes outside `NavigationView` default to `false` so they keep
/// their own `ThemedAppBar`.
class NavigationShellScope extends InheritedWidget {
  const NavigationShellScope({
    super.key,
    required this.usesTopNavigation,
    this.controller,
    required super.child,
  });

  final bool usesTopNavigation;
  final ShellTopBarController? controller;

  static bool usesTopNavigationOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<NavigationShellScope>();
    return scope?.usesTopNavigation ?? false;
  }

  static ShellTopBarController? controllerOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<NavigationShellScope>();
    return scope?.controller;
  }

  @override
  bool updateShouldNotify(covariant NavigationShellScope oldWidget) =>
      usesTopNavigation != oldWidget.usesTopNavigation ||
      controller != oldWidget.controller;
}
