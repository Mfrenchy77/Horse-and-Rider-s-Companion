import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

typedef ShellBackHandler = FutureOr<bool> Function();

/// Change notifier signaled whenever any observed shell or branch [Navigator]
/// pushes, pops, replaces, or removes a route.
class ShellNavigationNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}

/// Tracks the top [Route] of an observed [Navigator] and signals
/// [notifier] on every stack mutation so `NavigationView` can sync its leading
/// action state with settled navigation rather than transient build state.
class ShellNavigatorObserver extends NavigatorObserver {
  ShellNavigatorObserver(this.notifier);

  final ShellNavigationNotifier notifier;
  final List<Route<dynamic>> _routes = <Route<dynamic>>[];

  Route<dynamic>? get topRoute => _routes.isEmpty ? null : _routes.last;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.add(route);
    notifier.notify();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    notifier.notify();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    notifier.notify();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (index >= 0) {
      if (newRoute != null) {
        _routes[index] = newRoute;
      } else {
        _routes.removeAt(index);
      }
    } else if (newRoute != null) {
      _routes.add(newRoute);
    }
    notifier.notify();
  }
}

class _ScopedBackEntry {
  const _ScopedBackEntry({
    required this.token,
    required this.handler,
    this.branchIndex,
    this.routeToken,
    this.accountKey,
    this.isAlive,
  });

  final Object token;
  final ShellBackHandler handler;
  final int? branchIndex;
  final Object? routeToken;
  final String? accountKey;
  final bool Function()? isAlive;
}

class _ScopedDrawerEntry {
  const _ScopedDrawerEntry({
    required this.token,
    required this.onToggle,
    this.branchIndex,
    this.routeToken,
    this.accountKey,
    this.isAlive,
  });

  final Object token;
  final VoidCallback onToggle;
  final int? branchIndex;
  final Object? routeToken;
  final String? accountKey;
  final bool Function()? isAlive;
}

/// Identifies which `StatefulNavigationShell` branch a subtree belongs to so
/// `ShellTopBarController` can ignore retained offstage branches.
class NavigationBranchScope extends InheritedWidget {
  const NavigationBranchScope({
    super.key,
    required this.branchIndex,
    required super.child,
  });

  final int branchIndex;

  static int? maybeBranchIndexOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<NavigationBranchScope>();
    return scope?.branchIndex;
  }

  @override
  bool updateShouldNotify(covariant NavigationBranchScope oldWidget) =>
      branchIndex != oldWidget.branchIndex;
}

/// Coordinates optional branch-level leading-slot overrides (such as a local
/// back-history handler or Profile drawer toggle) with the desktop top bar.
///
/// Registrations can be scoped by branch index, route token, account key, and
/// widget liveness so retained offstage branches, disposed widgets, or prior
/// accounts cannot intercept actions for the active visible route.
class ShellTopBarController extends ChangeNotifier {
  final List<_ScopedBackEntry> _backHandlers = [];
  final List<_ScopedDrawerEntry> _drawerToggles = [];

  int _activeBranchIndex = 0;
  Object? _activeRouteToken;
  String? _activeAccountKey;
  bool _notifyScheduled = false;
  bool _disposed = false;

  int get activeBranchIndex => _activeBranchIndex;
  Object? get activeRouteToken => _activeRouteToken;
  String? get activeAccountKey => _activeAccountKey;

  void setActiveContext({
    required int branchIndex,
    Object? routeToken,
    String? accountKey,
  }) {
    if (_disposed) return;
    final accountChanged = _activeAccountKey != accountKey;
    final contextChanged =
        _activeBranchIndex != branchIndex ||
        !identical(_activeRouteToken, routeToken) ||
        accountChanged;

    final previousHasDrawer = hasDrawerToggle;
    _activeBranchIndex = branchIndex;
    _activeRouteToken = routeToken;
    _activeAccountKey = accountKey;

    if (accountChanged) {
      _backHandlers.removeWhere(
        (entry) => entry.accountKey != null && entry.accountKey != accountKey,
      );
      _drawerToggles.removeWhere(
        (entry) => entry.accountKey != null && entry.accountKey != accountKey,
      );
    }
    _pruneDeadEntries();

    final nextHasDrawer = hasDrawerToggle;
    if (contextChanged &&
        (previousHasDrawer != nextHasDrawer || accountChanged)) {
      _safeNotifyListeners();
    }
  }

  bool _matchesScope({
    int? branchIndex,
    Object? routeToken,
    String? accountKey,
  }) {
    if (branchIndex != null && branchIndex != _activeBranchIndex) {
      return false;
    }
    if (routeToken != null && !identical(routeToken, _activeRouteToken)) {
      return false;
    }
    if (accountKey != null && accountKey != _activeAccountKey) {
      return false;
    }
    return true;
  }

  void _pruneDeadEntries() {
    _backHandlers.removeWhere(
      (entry) => entry.isAlive != null && !entry.isAlive!(),
    );
    _drawerToggles.removeWhere(
      (entry) => entry.isAlive != null && !entry.isAlive!(),
    );
  }

  void _safeNotifyListeners() {
    if (_disposed) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      if (_notifyScheduled) return;
      _notifyScheduled = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _notifyScheduled = false;
        if (!_disposed) {
          notifyListeners();
        }
      });
      return;
    }
    notifyListeners();
  }

  bool get hasDrawerToggle {
    _pruneDeadEntries();
    for (var i = _drawerToggles.length - 1; i >= 0; i--) {
      final entry = _drawerToggles[i];
      if (_matchesScope(
        branchIndex: entry.branchIndex,
        routeToken: entry.routeToken,
        accountKey: entry.accountKey,
      )) {
        return true;
      }
    }
    return false;
  }

  void registerBackHandler(
    Object token,
    ShellBackHandler handler, {
    int? branchIndex,
    Object? routeToken,
    String? accountKey,
    bool Function()? isAlive,
  }) {
    if (_disposed) return;
    _backHandlers.removeWhere((entry) => identical(entry.token, token));
    _backHandlers.add(
      _ScopedBackEntry(
        token: token,
        handler: handler,
        branchIndex: branchIndex,
        routeToken: routeToken,
        accountKey: accountKey,
        isAlive: isAlive,
      ),
    );
  }

  void unregisterBackHandler(Object token) {
    _backHandlers.removeWhere((entry) => identical(entry.token, token));
  }

  Future<bool> handleBack() async {
    if (_disposed) return false;
    _pruneDeadEntries();
    // Snapshot active entries so handlers that unregister/replace themselves
    // during execution cannot corrupt iteration.
    final candidates = [
      for (final entry in _backHandlers)
        if (_matchesScope(
          branchIndex: entry.branchIndex,
          routeToken: entry.routeToken,
          accountKey: entry.accountKey,
        ))
          entry,
    ];
    for (var i = candidates.length - 1; i >= 0; i--) {
      final entry = candidates[i];
      if (entry.isAlive != null && !entry.isAlive!()) continue;
      if (await entry.handler()) {
        return true;
      }
    }
    return false;
  }

  void registerDrawerToggle(
    Object token,
    VoidCallback onToggle, {
    int? branchIndex,
    Object? routeToken,
    String? accountKey,
    bool Function()? isAlive,
  }) {
    if (_disposed) return;
    final previous = hasDrawerToggle;
    _drawerToggles.removeWhere((entry) => identical(entry.token, token));
    _drawerToggles.add(
      _ScopedDrawerEntry(
        token: token,
        onToggle: onToggle,
        branchIndex: branchIndex,
        routeToken: routeToken,
        accountKey: accountKey,
        isAlive: isAlive,
      ),
    );
    if (!previous ||
        _matchesScope(
          branchIndex: branchIndex,
          routeToken: routeToken,
          accountKey: accountKey,
        )) {
      _safeNotifyListeners();
    }
  }

  void unregisterDrawerToggle(Object token) {
    final previous = hasDrawerToggle;
    final removedCountBefore = _drawerToggles.length;
    _drawerToggles.removeWhere((entry) => identical(entry.token, token));
    if (removedCountBefore != _drawerToggles.length &&
        previous != hasDrawerToggle) {
      _safeNotifyListeners();
    }
  }

  void toggleDrawer() {
    if (_disposed) return;
    _pruneDeadEntries();
    final candidates = [
      for (final entry in _drawerToggles)
        if (_matchesScope(
          branchIndex: entry.branchIndex,
          routeToken: entry.routeToken,
          accountKey: entry.accountKey,
        ))
          entry,
    ];
    for (var i = candidates.length - 1; i >= 0; i--) {
      final entry = candidates[i];
      if (entry.isAlive != null && !entry.isAlive!()) continue;
      entry.onToggle();
      return;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _backHandlers.clear();
    _drawerToggles.clear();
    super.dispose();
  }
}

/// Context-bound facade returned by [NavigationShellScope.controllerOf] so
/// branch widgets automatically scope their back/drawer handlers to the
/// calling branch, route, account, and element lifetime.
class _ScopedShellTopBarController extends ShellTopBarController {
  _ScopedShellTopBarController(
    this._delegate, {
    required this.branchIndex,
    required this.routeToken,
    required this.accountKey,
    required this.isAlive,
  });

  final ShellTopBarController _delegate;
  final int? branchIndex;
  final Object? routeToken;
  final String? accountKey;
  final bool Function() isAlive;

  @override
  int get activeBranchIndex => _delegate.activeBranchIndex;

  @override
  Object? get activeRouteToken => _delegate.activeRouteToken;

  @override
  String? get activeAccountKey => _delegate.activeAccountKey;

  @override
  bool get hasDrawerToggle => _delegate.hasDrawerToggle;

  @override
  void setActiveContext({
    required int branchIndex,
    Object? routeToken,
    String? accountKey,
  }) => _delegate.setActiveContext(
    branchIndex: branchIndex,
    routeToken: routeToken,
    accountKey: accountKey,
  );

  @override
  void registerBackHandler(
    Object token,
    ShellBackHandler handler, {
    int? branchIndex,
    Object? routeToken,
    String? accountKey,
    bool Function()? isAlive,
  }) {
    _delegate.registerBackHandler(
      token,
      handler,
      branchIndex: branchIndex ?? this.branchIndex,
      routeToken: routeToken ?? this.routeToken,
      accountKey: accountKey ?? this.accountKey,
      isAlive: isAlive ?? this.isAlive,
    );
  }

  @override
  void unregisterBackHandler(Object token) =>
      _delegate.unregisterBackHandler(token);

  @override
  Future<bool> handleBack() => _delegate.handleBack();

  @override
  void registerDrawerToggle(
    Object token,
    VoidCallback onToggle, {
    int? branchIndex,
    Object? routeToken,
    String? accountKey,
    bool Function()? isAlive,
  }) {
    _delegate.registerDrawerToggle(
      token,
      onToggle,
      branchIndex: branchIndex ?? this.branchIndex,
      routeToken: routeToken ?? this.routeToken,
      accountKey: accountKey ?? this.accountKey,
      isAlive: isAlive ?? this.isAlive,
    );
  }

  @override
  void unregisterDrawerToggle(Object token) =>
      _delegate.unregisterDrawerToggle(token);

  @override
  void toggleDrawer() => _delegate.toggleDrawer();

  @override
  void addListener(VoidCallback listener) => _delegate.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _delegate.removeListener(listener);
}

/// Exposes whether the active navigation shell places top-level destinations
/// in the persistent desktop top navigation bar rather than a bottom bar.
///
/// Standalone routes outside `NavigationView` (or without a shell controller)
/// default to `false` so they keep their own `ThemedAppBar`.
class NavigationShellScope extends InheritedWidget {
  const NavigationShellScope({
    super.key,
    required this.usesTopNavigation,
    this.controller,
    this.activeAccountKey,
    required super.child,
  });

  final bool usesTopNavigation;
  final ShellTopBarController? controller;
  final String? activeAccountKey;

  static bool usesTopNavigationOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<NavigationShellScope>();
    return (scope?.usesTopNavigation ?? false) && scope?.controller != null;
  }

  static ShellTopBarController? controllerOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<NavigationShellScope>();
    final controller = scope?.controller;
    if (controller == null) return null;
    return _ScopedShellTopBarController(
      controller,
      branchIndex: NavigationBranchScope.maybeBranchIndexOf(context),
      routeToken: ModalRoute.of(context),
      accountKey: scope?.activeAccountKey,
      isAlive: () => context.mounted,
    );
  }

  @override
  bool updateShouldNotify(covariant NavigationShellScope oldWidget) =>
      usesTopNavigation != oldWidget.usesTopNavigation ||
      controller != oldWidget.controller ||
      activeAccountKey != oldWidget.activeAccountKey;
}
