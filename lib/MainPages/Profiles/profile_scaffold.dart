import 'package:flutter/material.dart';
import 'package:horseandriderscompanion/CommonWidgets/themed_app_bar.dart';
import 'package:horseandriderscompanion/MainPages/Navigator/navigation_shell_scope.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Keeps each profile's actions in one place, even when the window changes
/// between the phone AppBar and the shared desktop header.
class ProfileScaffold extends StatefulWidget {
  const ProfileScaffold({
    super.key,
    required this.title,
    required this.profileId,
    required this.actions,
    required this.body,
    this.scaffoldKey,
    this.backgroundColor,
    this.leading,
    this.drawer,
    this.onDrawerChanged,
  });

  final String title;
  final String? profileId;
  final List<Widget> actions;
  final Widget body;
  final GlobalKey<ScaffoldState>? scaffoldKey;
  final Color? backgroundColor;
  final Widget? leading;
  final Widget? drawer;
  final DrawerCallback? onDrawerChanged;

  @override
  State<ProfileScaffold> createState() => _ProfileScaffoldState();
}

class _ProfileScaffoldState extends State<ProfileScaffold> {
  ShellTopBarController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _unregister();
    if (NavigationShellScope.usesTopNavigationOf(context)) {
      _controller = NavigationShellScope.controllerOf(context);
      _register();
    }
  }

  @override
  void didUpdateWidget(ProfileScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.drawer != oldWidget.drawer ||
        widget.scaffoldKey != oldWidget.scaffoldKey ||
        widget.profileId != oldWidget.profileId ||
        widget.title != oldWidget.title ||
        widget.actions.length != oldWidget.actions.length) {
      _controller?.unregisterDrawerToggle(this);
      _register();
    }
  }

  void _unregister() {
    _controller?.unregisterDrawerToggle(this);
    _controller?.unregisterHeaderSlot(this);
    _controller = null;
  }

  @override
  void dispose() {
    _unregister();
    super.dispose();
  }

  void _register() {
    final controller = _controller;
    if (controller == null) return;
    if (widget.drawer != null) {
      controller.registerDrawerToggle(
        this,
        () {
          final scaffold = widget.scaffoldKey?.currentState;
          if (scaffold == null || !scaffold.hasDrawer) return;
          if (scaffold.isDrawerOpen) {
            scaffold.closeDrawer();
          } else {
            scaffold.openDrawer();
          }
        },
        onClose: () {
          final scaffold = widget.scaffoldKey?.currentState;
          if (scaffold != null && scaffold.isDrawerOpen) {
            scaffold.closeDrawer();
          }
        },
      );
    }
    final width = widget.actions.length * AppTokens.minTouchTarget;
    final actions = widget.actions;
    controller.registerHeaderSlot(
      this,
      ShellHeaderSlotConfig(
        semanticHeading: widget.title,
        revisionKey: widget.profileId,
        compactWidth: width,
        preferredWidth: width,
        builder: (_, _, colors) => IconButtonTheme(
          key: ObjectKey(this),
          data: IconButtonThemeData(
            style: IconButton.styleFrom(
              fixedSize: const Size.square(AppTokens.minTouchTarget),
              visualDensity: VisualDensity.standard,
              foregroundColor: colors.foreground,
              hoverColor: colors.hoverFill,
              focusColor: colors.hoverFill,
            ),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: actions),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    key: widget.scaffoldKey,
    backgroundColor: widget.backgroundColor,
    drawer: widget.drawer,
    onDrawerChanged: widget.onDrawerChanged,
    appBar: _controller == null
        ? ThemedAppBar(
            leading: widget.leading,
            title: Text(widget.title),
            actions: widget.actions,
          )
        : null,
    body: widget.body,
  );
}
