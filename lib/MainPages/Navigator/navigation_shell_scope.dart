import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

typedef ShellBackHandler = FutureOr<bool> Function();

/// Outcome of dispatching Back through registered `ShellTopBarController`
/// handlers.
enum ShellBackHandleResult { handled, notHandled, abortedStale }

/// Responsive density chosen for a page's contextual tools inside the unified
/// desktop header based on the space beside the centered brand.
enum ShellHeaderLayoutMode { preferred, compact }

/// High-contrast foreground and translucent pill colors derived from the active
/// `DesktopTopNavigationBar` gradient chrome.
class ShellHeaderChromeColors {
  const ShellHeaderChromeColors({
    required this.foreground,
    required this.mutedForeground,
    required this.accent,
    required this.pillFill,
    required this.pillBorder,
    required this.hoverFill,
    required this.focusBorder,
    required this.inputFill,
    required this.inputBorder,
  });

  final Color foreground;
  final Color mutedForeground;
  final Color accent;
  final Color pillFill;
  final Color pillBorder;
  final Color hoverFill;
  final Color focusBorder;
  final Color inputFill;
  final Color inputBorder;
}

typedef ShellHeaderSlotBuilder =
    Widget Function(
      BuildContext context,
      ShellHeaderLayoutMode mode,
      ShellHeaderChromeColors colors,
    );

typedef ShellHeaderSearchBuilder =
    Widget Function(BuildContext context, ShellHeaderChromeColors colors);

/// Contextual tools contributed by the active page to the end of row one.
class ShellHeaderSlotConfig {
  const ShellHeaderSlotConfig({
    required this.preferredWidth,
    required this.compactWidth,
    required this.builder,
    this.searchBuilder,
    this.semanticHeading,
    this.revisionKey,
  });

  final double preferredWidth;
  final double compactWidth;
  final ShellHeaderSlotBuilder builder;

  /// An open search temporarily occupies the brand's position in row one.
  final ShellHeaderSearchBuilder? searchBuilder;
  final String? semanticHeading;
  final Object? revisionKey;

  bool sameLayoutSignature(ShellHeaderSlotConfig other) =>
      preferredWidth == other.preferredWidth &&
      compactWidth == other.compactWidth &&
      (searchBuilder == null) == (other.searchBuilder == null) &&
      semanticHeading == other.semanticHeading &&
      revisionKey == other.revisionKey;
}

class _ScopedHeaderSlotEntry {
  const _ScopedHeaderSlotEntry({
    required this.token,
    required this.config,
    this.branchIndex,
    this.routeToken,
    this.accountKey,
    this.isAlive,
  });

  final Object token;
  final ShellHeaderSlotConfig config;
  final int? branchIndex;
  final Object? routeToken;
  final String? accountKey;
  final bool Function()? isAlive;
}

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

  /// Returns whether [route] represents a navigable page (as opposed to a
  /// transient [PopupRoute] such as a dropdown menu, dialog, or bottom sheet).
  static bool isPageRoute(Route<dynamic> route) =>
      route is PageRoute || route.settings is Page;

  Route<dynamic>? get topRoute => _routes.isEmpty ? null : _routes.last;

  Route<dynamic>? topPageRouteFor(NavigatorState? targetNavigator) {
    for (var i = _routes.length - 1; i >= 0; i--) {
      final route = _routes[i];
      if ((targetNavigator == null ||
              identical(route.navigator, targetNavigator)) &&
          isPageRoute(route)) {
        return route;
      }
    }
    return null;
  }

  Route<dynamic>? get topPageRoute => topPageRouteFor(navigator);

  int pageCountFor(NavigatorState? targetNavigator) {
    var count = 0;
    for (final route in _routes) {
      if ((targetNavigator == null ||
              identical(route.navigator, targetNavigator)) &&
          isPageRoute(route)) {
        count++;
      }
    }
    return count;
  }

  int get pageCount => pageCountFor(navigator);

  bool canPopPageFor(NavigatorState? targetNavigator) {
    if (pageCountFor(targetNavigator) > 1) return true;
    final topPage = topPageRouteFor(targetNavigator);
    return topPage?.willHandlePopInternally ?? false;
  }

  bool hasPopupRouteFor(NavigatorState? targetNavigator) {
    for (var i = _routes.length - 1; i >= 0; i--) {
      final route = _routes[i];
      if (targetNavigator != null &&
          !identical(route.navigator, targetNavigator)) {
        continue;
      }
      return !isPageRoute(route);
    }
    return false;
  }

  bool get canPopPage => canPopPageFor(navigator);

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
    required this.registrationId,
    required this.token,
    required this.handler,
    this.branchIndex,
    this.routeToken,
    this.accountKey,
    this.isAlive,
  });

  final int registrationId;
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
    this.onClose,
    this.branchIndex,
    this.routeToken,
    this.accountKey,
    this.isAlive,
  });

  final Object token;
  final VoidCallback onToggle;
  final VoidCallback? onClose;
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
  final List<_ScopedHeaderSlotEntry> _headerSlots = [];

  int _activeBranchIndex = 0;
  Object? _activeRouteToken;
  String? _activeAccountKey;
  int _contextEpoch = 0;
  int _nextBackRegistrationId = 1;
  bool _notifyScheduled = false;
  bool _disposed = false;

  int get activeBranchIndex => _activeBranchIndex;
  Object? get activeRouteToken => _activeRouteToken;
  String? get activeAccountKey => _activeAccountKey;
  int get contextEpoch => _contextEpoch;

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
    final previousSlotEntry = _activeHeaderSlotEntry();
    final drawersToClose = <VoidCallback>[];
    _activeBranchIndex = branchIndex;
    _activeRouteToken = routeToken;
    _activeAccountKey = accountKey;
    if (contextChanged) {
      _contextEpoch++;
      for (final entry in _drawerToggles) {
        if (entry.onClose == null) continue;
        if (entry.isAlive != null && !entry.isAlive!()) continue;
        if (!_matchesScope(
          branchIndex: entry.branchIndex,
          routeToken: entry.routeToken,
          accountKey: entry.accountKey,
        )) {
          drawersToClose.add(entry.onClose!);
        }
      }
    }

    if (accountChanged) {
      _backHandlers.removeWhere(
        (entry) => entry.accountKey != null && entry.accountKey != accountKey,
      );
      _drawerToggles.removeWhere(
        (entry) => entry.accountKey != null && entry.accountKey != accountKey,
      );
      _headerSlots.removeWhere(
        (entry) => entry.accountKey != null && entry.accountKey != accountKey,
      );
    }
    _pruneDeadEntries();

    if (drawersToClose.isNotEmpty) {
      _scheduleDrawerCloses(drawersToClose);
    }

    final nextHasDrawer = hasDrawerToggle;
    final nextSlotEntry = _activeHeaderSlotEntry();
    final slotChanged =
        !identical(previousSlotEntry?.token, nextSlotEntry?.token) ||
        previousSlotEntry?.config.revisionKey !=
            nextSlotEntry?.config.revisionKey;
    if (contextChanged &&
        (previousHasDrawer != nextHasDrawer || accountChanged || slotChanged)) {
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
    _headerSlots.removeWhere(
      (entry) => entry.isAlive != null && !entry.isAlive!(),
    );
  }

  void _scheduleDrawerCloses(List<VoidCallback> callbacks) {
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (_disposed) return;
        for (final close in callbacks) {
          close();
        }
      });
      return;
    }
    for (final close in callbacks) {
      close();
    }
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
        registrationId: _nextBackRegistrationId++,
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

  bool _isBackRegistrationActive(int registrationId) =>
      _backHandlers.any((entry) => entry.registrationId == registrationId);

  bool _sameExecutionContext({
    required int epoch,
    required int branchIndex,
    required Object? routeToken,
    required String? accountKey,
  }) =>
      !_disposed &&
      _contextEpoch == epoch &&
      _activeBranchIndex == branchIndex &&
      identical(_activeRouteToken, routeToken) &&
      _activeAccountKey == accountKey;

  Future<ShellBackHandleResult> handleBackWithResult() async {
    if (_disposed) return ShellBackHandleResult.abortedStale;
    final startEpoch = _contextEpoch;
    final startBranch = _activeBranchIndex;
    final startRouteToken = _activeRouteToken;
    final startAccountKey = _activeAccountKey;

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
      if (!_sameExecutionContext(
        epoch: startEpoch,
        branchIndex: startBranch,
        routeToken: startRouteToken,
        accountKey: startAccountKey,
      )) {
        return ShellBackHandleResult.abortedStale;
      }
      final entry = candidates[i];
      if (!_isBackRegistrationActive(entry.registrationId)) continue;
      if (entry.isAlive != null && !entry.isAlive!()) continue;
      final handled = await entry.handler();
      if (handled) {
        return ShellBackHandleResult.handled;
      }
      if (!_sameExecutionContext(
            epoch: startEpoch,
            branchIndex: startBranch,
            routeToken: startRouteToken,
            accountKey: startAccountKey,
          ) ||
          !_isBackRegistrationActive(entry.registrationId)) {
        return ShellBackHandleResult.abortedStale;
      }
    }
    if (!_sameExecutionContext(
      epoch: startEpoch,
      branchIndex: startBranch,
      routeToken: startRouteToken,
      accountKey: startAccountKey,
    )) {
      return ShellBackHandleResult.abortedStale;
    }
    return ShellBackHandleResult.notHandled;
  }

  Future<bool> handleBack() async =>
      (await handleBackWithResult()) == ShellBackHandleResult.handled;

  void registerDrawerToggle(
    Object token,
    VoidCallback onToggle, {
    VoidCallback? onClose,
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
        onClose: onClose,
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

  _ScopedHeaderSlotEntry? _activeHeaderSlotEntry() {
    _pruneDeadEntries();
    for (var i = _headerSlots.length - 1; i >= 0; i--) {
      final entry = _headerSlots[i];
      if (_matchesScope(
        branchIndex: entry.branchIndex,
        routeToken: entry.routeToken,
        accountKey: entry.accountKey,
      )) {
        return entry;
      }
    }
    return null;
  }

  ShellHeaderSlotConfig? get activeHeaderSlot =>
      _activeHeaderSlotEntry()?.config;

  void registerHeaderSlot(
    Object token,
    ShellHeaderSlotConfig config, {
    int? branchIndex,
    Object? routeToken,
    String? accountKey,
    bool Function()? isAlive,
  }) {
    if (_disposed) return;
    _ScopedHeaderSlotEntry? existing;
    for (final entry in _headerSlots) {
      if (identical(entry.token, token)) {
        existing = entry;
        break;
      }
    }
    final changed =
        existing == null ||
        existing.branchIndex != branchIndex ||
        !identical(existing.routeToken, routeToken) ||
        existing.accountKey != accountKey ||
        !existing.config.sameLayoutSignature(config);

    _headerSlots.removeWhere((entry) => identical(entry.token, token));
    _headerSlots.add(
      _ScopedHeaderSlotEntry(
        token: token,
        config: config,
        branchIndex: branchIndex,
        routeToken: routeToken,
        accountKey: accountKey,
        isAlive: isAlive,
      ),
    );
    if (changed &&
        _matchesScope(
          branchIndex: branchIndex,
          routeToken: routeToken,
          accountKey: accountKey,
        )) {
      _safeNotifyListeners();
    }
  }

  void unregisterHeaderSlot(Object token) {
    final previous = _activeHeaderSlotEntry();
    final removedCountBefore = _headerSlots.length;
    _headerSlots.removeWhere((entry) => identical(entry.token, token));
    if (removedCountBefore != _headerSlots.length &&
        identical(previous?.token, token)) {
      _safeNotifyListeners();
    }
  }

  void refreshHeaderSlot() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _backHandlers.clear();
    _drawerToggles.clear();
    _headerSlots.clear();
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
  int get contextEpoch => _delegate.contextEpoch;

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
  Future<ShellBackHandleResult> handleBackWithResult() =>
      _delegate.handleBackWithResult();

  @override
  Future<bool> handleBack() => _delegate.handleBack();

  @override
  void registerDrawerToggle(
    Object token,
    VoidCallback onToggle, {
    VoidCallback? onClose,
    int? branchIndex,
    Object? routeToken,
    String? accountKey,
    bool Function()? isAlive,
  }) {
    _delegate.registerDrawerToggle(
      token,
      onToggle,
      onClose: onClose,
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
  ShellHeaderSlotConfig? get activeHeaderSlot => _delegate.activeHeaderSlot;

  @override
  void registerHeaderSlot(
    Object token,
    ShellHeaderSlotConfig config, {
    int? branchIndex,
    Object? routeToken,
    String? accountKey,
    bool Function()? isAlive,
  }) {
    _delegate.registerHeaderSlot(
      token,
      config,
      branchIndex: branchIndex ?? this.branchIndex,
      routeToken: routeToken ?? this.routeToken,
      accountKey: accountKey ?? this.accountKey,
      isAlive: isAlive ?? this.isAlive,
    );
  }

  @override
  void unregisterHeaderSlot(Object token) =>
      _delegate.unregisterHeaderSlot(token);

  @override
  void refreshHeaderSlot() => _delegate.refreshHeaderSlot();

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
    this.shellAvailableWidth,
    required super.child,
  });

  final bool usesTopNavigation;
  final ShellTopBarController? controller;
  final String? activeAccountKey;
  final double? shellAvailableWidth;

  static bool usesTopNavigationOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<NavigationShellScope>();
    return (scope?.usesTopNavigation ?? false) && scope?.controller != null;
  }

  static double? availableWidthOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<NavigationShellScope>();
    return scope?.shellAvailableWidth;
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
      activeAccountKey != oldWidget.activeAccountKey ||
      shellAvailableWidth != oldWidget.shellAvailableWidth;
}
