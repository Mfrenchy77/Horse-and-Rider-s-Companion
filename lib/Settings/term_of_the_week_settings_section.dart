import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/Settings/term_of_the_week_preferences.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Utilities/notifications/fcm_service.dart';
import 'package:horseandriderscompanion/Utilities/notifications/push_notification_service.dart';

/// Independent Settings card for **Term of the Week** notifications.
///
/// Persists to `NotificationPreferences/{uid}/categories/termOfTheWeek` without
/// touching New Resource settings. The master switch is derived from the
/// explicitly chosen channels (`Email`, `Push on my enabled devices`). Device
/// push buttons are strictly transport-only and never subscribe a rider on
/// their own.
class TermOfTheWeekSettingsSection extends StatefulWidget {
  const TermOfTheWeekSettingsSection({
    super.key,
    this.preferencesStore,
    this.pushService,
  });

  final TermOfTheWeekPreferencesStore? preferencesStore;
  final PushNotificationService? pushService;

  @override
  State<TermOfTheWeekSettingsSection> createState() =>
      _TermOfTheWeekSettingsSectionState();
}

class _TermOfTheWeekSettingsSectionState
    extends State<TermOfTheWeekSettingsSection> {
  StreamSubscription<TermOfTheWeekPreferences>? _prefsSub;
  String _subscribedUid = '';
  TermOfTheWeekPreferences _prefs = const TermOfTheWeekPreferences();
  PushDeviceState _deviceState = const PushDeviceState(
    status: PushDeviceStatus.permissionNeeded,
  );
  bool _loading = true;
  bool _saving = false;
  bool _updatingDevicePush = false;
  bool _choosingChannels = false;
  String? _statusMessage;
  String? _errorMessage;

  InMemoryTermOfTheWeekPreferencesStore? _fallbackStore;

  TermOfTheWeekPreferencesStore _resolveStore(BuildContext context) {
    if (widget.preferencesStore != null) return widget.preferencesStore!;
    try {
      return context.read<TermOfTheWeekPreferencesStore>();
    } catch (_) {
      if (Firebase.apps.isNotEmpty) {
        return FirestoreTermOfTheWeekPreferencesStore();
      }
      return _fallbackStore ??= InMemoryTermOfTheWeekPreferencesStore();
    }
  }

  PushNotificationService _resolvePushService(BuildContext context) {
    if (widget.pushService != null) return widget.pushService!;
    try {
      return context.read<PushNotificationService>();
    } catch (_) {
      if (Firebase.apps.isNotEmpty) {
        return const FcmService();
      }
      return const NoOpPushNotificationService();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = context.read<AppCubit>().state;
    final uid = state.user.id.trim();
    if (uid.isNotEmpty && uid != _subscribedUid) {
      _subscribe(uid: uid, email: state.user.email);
    }
  }

  void _subscribe({required String uid, required String email}) {
    _subscribedUid = uid;
    _prefsSub?.cancel();
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    _prefsSub = _resolveStore(context)
        .watch(uid)
        .listen(
          (next) {
            if (!mounted) return;
            setState(() {
              _prefs = next;
              _loading = false;
              if (next.isEnabled) {
                _choosingChannels = true;
              }
            });
          },
          onError: (_) {
            if (!mounted) return;
            setState(() {
              _loading = false;
              _errorMessage = 'Could not load Term of the Week preferences.';
            });
          },
        );
    unawaited(_refreshDeviceStatus(email));
  }

  Future<void> _refreshDeviceStatus(String email) async {
    final status = await _resolvePushService(context).getDeviceStatus(email);
    if (!mounted) return;
    setState(() => _deviceState = status);
  }

  @override
  void dispose() {
    _prefsSub?.cancel();
    unawaited(_fallbackStore?.close());
    super.dispose();
  }

  Future<void> _handleMasterSwitch(AppState appState, bool turnOn) async {
    if (!turnOn) {
      setState(() {
        _choosingChannels = false;
        _saving = true;
        _errorMessage = null;
        _statusMessage = null;
      });
      try {
        await _resolveStore(context).disableAll(uid: appState.user.id);
        if (!mounted) return;
        setState(() => _saving = false);
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _saving = false;
          _errorMessage = 'Could not update Term of the Week preferences.';
        });
      }
      return;
    }

    // Turning On requires at least one explicitly chosen channel; reveal the
    // channel choices without silently subscribing to Email or Push.
    setState(() {
      _choosingChannels = true;
      _errorMessage = null;
      _statusMessage = 'Choose Email, Push on my enabled devices, or both.';
    });
  }

  Future<void> _toggleEmail(AppState appState, {bool? checked}) async {
    final enabled = checked ?? false;
    setState(() {
      _saving = true;
      _errorMessage = null;
      _statusMessage = null;
    });
    try {
      await _resolveStore(
        context,
      ).setEmailEnabled(uid: appState.user.id, enabled: enabled);
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (!enabled && !_prefs.pushEnabled) {
          _choosingChannels = false;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorMessage = 'Could not update Term of the Week email preference.';
      });
    }
  }

  Future<void> _togglePush(AppState appState, {bool? checked}) async {
    final enabled = checked ?? false;
    setState(() {
      _saving = true;
      _errorMessage = null;
      _statusMessage = null;
    });
    try {
      await _resolveStore(
        context,
      ).setPushEnabled(uid: appState.user.id, enabled: enabled);
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (!enabled && !_prefs.emailEnabled) {
          _choosingChannels = false;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorMessage = 'Could not update Term of the Week push preference.';
      });
    }
  }

  // Strictly transport-only: registers this device without subscribing to any
  // notification category.
  Future<void> _enableDevicePush(AppState appState) async {
    final email = appState.user.email.trim().toLowerCase();
    setState(() {
      _updatingDevicePush = true;
      _errorMessage = null;
      _statusMessage = null;
    });
    final nextStatus = await _resolvePushService(
      context,
    ).enableOnThisDevice(email, uid: appState.user.id);
    if (!mounted) return;
    setState(() {
      _deviceState = nextStatus;
      _updatingDevicePush = false;
      if (nextStatus.isEnabled) {
        _statusMessage =
            'Push is enabled on this device. Choose channels above to receive '
            'weekly terms.';
      }
    });
  }

  // Strictly transport-only: unregisters this device without altering any
  // category subscription or email preference.
  Future<void> _disableDevicePush(AppState appState) async {
    final email = appState.user.email.trim().toLowerCase();
    setState(() {
      _updatingDevicePush = true;
      _errorMessage = null;
      _statusMessage = null;
    });
    final nextStatus = await _resolvePushService(
      context,
    ).disableOnThisDevice(email);
    if (!mounted) return;
    setState(() {
      _deviceState = nextStatus;
      _updatingDevicePush = false;
      _statusMessage =
          'Push disabled on this device. Your notification subscriptions and '
          'email preferences were not changed.';
    });
  }

  String _deviceStatusCopy(PushDeviceState state) {
    return switch (state.status) {
      PushDeviceStatus.enabled =>
        'This device is enabled for push notifications.',
      PushDeviceStatus.permissionNeeded =>
        'Not enabled on this device yet. Enabling this device does not '
            'subscribe you automatically.',
      PushDeviceStatus.denied =>
        'Notifications are blocked in browser or device settings. '
            'Allow them there and try again.',
      PushDeviceStatus.unsupported =>
        'Push notifications are not supported in this browser or device.',
      PushDeviceStatus.missingWebConfig =>
        'Web push requires the Web Push VAPID key to be configured for this '
            'build.',
      PushDeviceStatus.error =>
        state.detail?.isNotEmpty ?? false
            ? state.detail!
            : 'Could not check push notification status on this device.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = AppTokens.secondaryTextColor(context);
    final accent = AppTokens.accentColor(context);
    final appState = context.watch<AppCubit>().state;
    final verifiedEmail = appState.user.email.trim();
    final showChannels = _prefs.isEnabled || _choosingChannels;

    return AppSurfaceCard(
      key: const Key('termOfTheWeekSettingsCard'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.menu_book_outlined, color: accent),
              const SizedBox(width: AppTokens.spaceSm),
              Expanded(
                child: Text(
                  'Term of the Week',
                  style: AppTokens.sectionTitleStyle(context),
                ),
              ),
              if (_saving)
                const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Discover an equestrian term with a short explanation and '
            'something to notice.',
            style: theme.textTheme.bodySmall?.copyWith(color: secondary),
          ),
          const SizedBox(height: AppTokens.spaceSm),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppTokens.spaceSm),
              child: LinearProgressIndicator(),
            )
          else ...[
            SwitchListTile(
              key: const Key('termOfTheWeekMasterSwitch'),
              contentPadding: EdgeInsets.zero,
              value: _prefs.isEnabled,
              onChanged: _saving
                  ? null
                  : (val) => _handleMasterSwitch(appState, val),
              title: const Text('Send me the weekly term'),
              subtitle: Text(
                _prefs.isEnabled
                    ? 'On — managed independently of New Resource updates.'
                    : 'Off — the weekly card stays readable in the Dictionary.',
                style: theme.textTheme.bodySmall?.copyWith(color: secondary),
              ),
            ),
            if (showChannels) ...[
              const Divider(height: AppTokens.spaceMd),
              CheckboxListTile(
                key: const Key('termOfTheWeekChannel_email'),
                contentPadding: EdgeInsets.zero,
                value: _prefs.emailEnabled,
                onChanged: _saving
                    ? null
                    : (val) => _toggleEmail(appState, checked: val),
                title: const Text('Email'),
                subtitle: Text(
                  verifiedEmail.isNotEmpty
                      ? 'Send to verified address $verifiedEmail'
                      : 'Send to your verified account email',
                  style: theme.textTheme.bodySmall?.copyWith(color: secondary),
                ),
              ),
              CheckboxListTile(
                key: const Key('termOfTheWeekChannel_push'),
                contentPadding: EdgeInsets.zero,
                value: _prefs.pushEnabled,
                onChanged: _saving
                    ? null
                    : (val) => _togglePush(appState, checked: val),
                title: const Text('Push on my enabled devices'),
                subtitle: Text(
                  _deviceStatusCopy(_deviceState),
                  key: const Key('termOfTheWeekDeviceStatusText'),
                  style: theme.textTheme.bodySmall?.copyWith(color: secondary),
                ),
              ),
              const SizedBox(height: AppTokens.spaceXs),
              Wrap(
                spacing: AppTokens.spaceSm,
                runSpacing: AppTokens.spaceXs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (!_deviceState.isEnabled)
                    OutlinedButton.icon(
                      key: const Key('termOfTheWeekEnableDevicePushButton'),
                      onPressed: _updatingDevicePush
                          ? null
                          : () => _enableDevicePush(appState),
                      icon: _updatingDevicePush
                          ? const SizedBox.square(
                              dimension: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(
                              Icons.notifications_active_outlined,
                              size: 18,
                            ),
                      label: const Text('Enable push on this device'),
                    )
                  else
                    TextButton.icon(
                      key: const Key('termOfTheWeekDisableDevicePushButton'),
                      onPressed: _updatingDevicePush
                          ? null
                          : () => _disableDevicePush(appState),
                      icon: const Icon(
                        Icons.notifications_off_outlined,
                        size: 18,
                      ),
                      label: const Text('Disable push on this device'),
                    ),
                ],
              ),
            ],
            if (_errorMessage != null) ...[
              const SizedBox(height: AppTokens.spaceSm),
              Text(
                _errorMessage!,
                key: const Key('termOfTheWeekErrorText'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ] else if (_statusMessage != null) ...[
              const SizedBox(height: AppTokens.spaceSm),
              Text(
                _statusMessage!,
                style: theme.textTheme.bodySmall?.copyWith(color: accent),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
