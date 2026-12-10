import 'dart:async';

import 'package:database_repository/database_repository.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/Settings/resource_notification_preferences.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';
import 'package:horseandriderscompanion/Utilities/notifications/fcm_service.dart';
import 'package:horseandriderscompanion/Utilities/notifications/push_notification_service.dart';

class _SelectableHorse {
  const _SelectableHorse({
    required this.id,
    required this.name,
    required this.roleLabel,
  });

  final String id;
  final String name;
  final String roleLabel;
}

/// Settings card for **"New Resources for skills I'm learning"**.
///
/// Allows verified signed-in riders to choose `Off`, `Weekly roundup`, or
/// `As they're added`, pick instant delivery channels (`Email`, `Push on this
/// device`, or explicitly both), request/inspect device push status explicitly,
/// and choose whether to match their own Learning skills and specific horses
/// they are authorized to view.
class ResourceNotificationsSettingsSection extends StatefulWidget {
  const ResourceNotificationsSettingsSection({
    super.key,
    this.preferencesStore,
    this.pushService,
  });

  final ResourceNotificationPreferencesStore? preferencesStore;
  final PushNotificationService? pushService;

  @override
  State<ResourceNotificationsSettingsSection> createState() =>
      _ResourceNotificationsSettingsSectionState();
}

class _ResourceNotificationsSettingsSectionState
    extends State<ResourceNotificationsSettingsSection> {
  StreamSubscription<ResourceNotificationPreferences>? _prefsSub;
  String _subscribedUid = '';
  ResourceNotificationPreferences _prefs =
      const ResourceNotificationPreferences();
  PushDeviceState _deviceState = const PushDeviceState(
    status: PushDeviceStatus.permissionNeeded,
  );
  bool _loading = true;
  bool _saving = false;
  bool _updatingDevicePush = false;
  String? _statusMessage;
  String? _errorMessage;

  InMemoryResourceNotificationPreferencesStore? _fallbackStore;

  ResourceNotificationPreferencesStore _resolveStore(BuildContext context) {
    if (widget.preferencesStore != null) return widget.preferencesStore!;
    try {
      return context.read<ResourceNotificationPreferencesStore>();
    } catch (_) {
      if (Firebase.apps.isNotEmpty) {
        return FirestoreResourceNotificationPreferencesStore();
      }
      return _fallbackStore ??= InMemoryResourceNotificationPreferencesStore();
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
    final store = _resolveStore(context);
    _prefsSub = store.watch(uid).listen(
      (next) {
        if (!mounted) return;
        setState(() {
          _prefs = next;
          _loading = false;
        });
      },
      onError: (_) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _errorMessage = 'Could not load notification preferences.';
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

  Future<void> _savePreferences(
    AppState appState,
    ResourceNotificationPreferences next, {
    String? feedback,
  }) async {
    final previous = _prefs;
    setState(() {
      _prefs = next;
      _saving = true;
      _errorMessage = null;
      _statusMessage = feedback;
    });
    final email = (appState.usersProfile?.email.trim().isNotEmpty ?? false)
        ? appState.usersProfile!.email.trim().toLowerCase()
        : appState.user.email.trim().toLowerCase();
    final riderProfileId = appState.usersProfile?.id.trim() ?? '';
    try {
      await _resolveStore(context).save(
        uid: appState.user.id,
        riderEmail: email,
        riderProfileId: riderProfileId,
        preferences: next,
        previousMode: previous.mode,
      );
      if (!mounted) return;
      setState(() => _saving = false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _prefs = previous;
        _saving = false;
        _errorMessage = 'Could not save notification preferences.';
      });
    }
  }

  Future<void> _updateMode(
    AppState appState,
    ResourceNotificationMode? nextMode,
  ) async {
    if (nextMode == null || nextMode == _prefs.mode) return;
    final shouldEnableEmail =
        nextMode == ResourceNotificationMode.weekly ||
        (nextMode == ResourceNotificationMode.instant &&
            !_prefs.hasInstantChannel) ||
        _prefs.emailEnabled;
    final next = _prefs.copyWith(
      mode: nextMode,
      emailEnabled: shouldEnableEmail,
    );
    await _savePreferences(appState, next);
  }

  Future<void> _toggleEmailChannel(AppState appState, {bool? checked}) async {
    final enabled = checked ?? false;
    if (!enabled && !_prefs.pushEnabled) {
      setState(() {
        _errorMessage =
            'Choose at least one delivery channel or switch notifications to '
            'Off.';
      });
      return;
    }
    await _savePreferences(appState, _prefs.copyWith(emailEnabled: enabled));
  }

  Future<void> _togglePushChannel(AppState appState, {bool? checked}) async {
    final wantPush = checked ?? false;
    if (!wantPush && !_prefs.emailEnabled) {
      setState(() {
        _errorMessage =
            'Choose at least one delivery channel or switch notifications to '
            'Off.';
      });
      return;
    }
    if (wantPush && !_deviceState.isEnabled) {
      await _enableDevicePush(appState);
      return;
    }
    await _savePreferences(appState, _prefs.copyWith(pushEnabled: wantPush));
  }

  Future<void> _enableDevicePush(
    AppState appState, {
    bool selectPushChannel = true,
  }) async {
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
    });
    if (nextStatus.isEnabled && selectPushChannel && !_prefs.pushEnabled) {
      await _savePreferences(
        appState,
        _prefs.copyWith(pushEnabled: true),
        feedback: 'Push notifications are enabled on this device.',
      );
    }
  }

  // Transport-only: disables push delivery on this device across categories
  // without changing the rider's category subscriptions or email preferences.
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

  List<_SelectableHorse> _authorizedHorses(RiderProfile? profile) {
    if (profile == null) return const [];
    final archivedIds = {
      for (final horse in profile.archivedHorses ?? const <BaseListItem>[])
        if ((horse.id ?? '').trim().isNotEmpty) horse.id!.trim(),
    };
    final byId = <String, _SelectableHorse>{};
    for (final horse in profile.ownedHorses ?? const <BaseListItem>[]) {
      final id = horse.id?.trim() ?? '';
      if (id.isEmpty || archivedIds.contains(id)) continue;
      final name = (horse.name?.trim().isNotEmpty ?? false)
          ? horse.name!.trim()
          : id;
      byId[id] = _SelectableHorse(id: id, name: name, roleLabel: 'Your horse');
    }
    for (final horse in profile.studentHorses ?? const <BaseListItem>[]) {
      final id = horse.id?.trim() ?? '';
      if (id.isEmpty || archivedIds.contains(id) || byId.containsKey(id)) {
        continue;
      }
      final name = (horse.name?.trim().isNotEmpty ?? false)
          ? horse.name!.trim()
          : id;
      byId[id] = _SelectableHorse(
        id: id,
        name: name,
        roleLabel: 'Student horse',
      );
    }
    final list = byId.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  String _deviceStatusCopy(PushDeviceState state) {
    return switch (state.status) {
      PushDeviceStatus.enabled =>
        'Push notifications are enabled on this device.',
      PushDeviceStatus.permissionNeeded =>
        'Not enabled on this device yet. Tap Enable push on this device.',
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

  IconData _deviceStatusIcon(PushDeviceState state) {
    return switch (state.status) {
      PushDeviceStatus.enabled => Icons.notifications_active_outlined,
      PushDeviceStatus.denied => Icons.notifications_off_outlined,
      PushDeviceStatus.unsupported ||
      PushDeviceStatus.missingWebConfig => Icons.info_outline,
      PushDeviceStatus.error => Icons.warning_amber_rounded,
      PushDeviceStatus.permissionNeeded => Icons.touch_app_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = AppTokens.secondaryTextColor(context);
    final accent = AppTokens.accentColor(context);
    final appState = context.watch<AppCubit>().state;
    final horses = _authorizedHorses(appState.usersProfile);
    final verifiedEmail = appState.user.email.trim();

    return AppSurfaceCard(
      key: const Key('resourceNotificationsSettingsCard'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.notifications_none_rounded, color: accent),
              const SizedBox(width: AppTokens.spaceSm),
              Expanded(
                child: Text(
                  "New Resources for skills I'm learning",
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
            'Hear when another rider shares a matching Resource for skills '
            'marked as Learning. Stays separate from connection requests and '
            'account emails.',
            style: theme.textTheme.bodySmall?.copyWith(color: secondary),
          ),
          const SizedBox(height: AppTokens.spaceMd),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppTokens.spaceSm),
              child: LinearProgressIndicator(),
            )
          else ...[
            RadioGroup<ResourceNotificationMode>(
              groupValue: _prefs.mode,
              onChanged: _saving
                  ? (_) {}
                  : (mode) => _updateMode(appState, mode),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RadioListTile<ResourceNotificationMode>(
                    key: const Key('resourceNotifMode_off'),
                    contentPadding: EdgeInsets.zero,
                    value: ResourceNotificationMode.off,
                    title: const Text('Off'),
                    subtitle: Text(
                      'No new Resource alerts. Default for all accounts.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: secondary,
                      ),
                    ),
                  ),
                  RadioListTile<ResourceNotificationMode>(
                    key: const Key('resourceNotifMode_weekly'),
                    contentPadding: EdgeInsets.zero,
                    value: ResourceNotificationMode.weekly,
                    title: const Text('Weekly roundup'),
                    subtitle: Text(
                      'Send one email grouping new matches by skill. '
                      'Skips weeks with no matches.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: secondary,
                      ),
                    ),
                  ),
                  RadioListTile<ResourceNotificationMode>(
                    key: const Key('resourceNotifMode_instant'),
                    contentPadding: EdgeInsets.zero,
                    value: ResourceNotificationMode.instant,
                    title: const Text("As they're added"),
                    subtitle: Text(
                      'Choose email, push on this device, or explicitly '
                      'select both.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: secondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_prefs.mode == ResourceNotificationMode.instant) ...[
              const Divider(height: AppTokens.spaceLg),
              Text(
                'Delivery channels',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppTokens.spaceXs),
              CheckboxListTile(
                key: const Key('resourceNotifChannel_email'),
                contentPadding: EdgeInsets.zero,
                value: _prefs.emailEnabled,
                onChanged: _saving
                    ? null
                    : (val) => _toggleEmailChannel(appState, checked: val),
                title: const Text('Email'),
                subtitle: Text(
                  verifiedEmail.isNotEmpty
                      ? 'Send to verified address $verifiedEmail'
                      : 'Send to your verified account email',
                  style: theme.textTheme.bodySmall?.copyWith(color: secondary),
                ),
              ),
              CheckboxListTile(
                key: const Key('resourceNotifChannel_push'),
                contentPadding: EdgeInsets.zero,
                value: _prefs.pushEnabled,
                onChanged: _saving || _updatingDevicePush
                    ? null
                    : (val) => _togglePushChannel(appState, checked: val),
                title: const Text('Push on this device'),
                subtitle: Row(
                  children: [
                    Icon(
                      _deviceStatusIcon(_deviceState),
                      size: 14,
                      color: secondary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _deviceStatusCopy(_deviceState),
                        key: const Key('pushDeviceStatusText'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: secondary,
                        ),
                      ),
                    ),
                  ],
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
                      key: const Key('enablePushOnThisDeviceButton'),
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
                      key: const Key('disablePushOnThisDeviceButton'),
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
            if (_prefs.isEnabled) ...[
              const Divider(height: AppTokens.spaceLg),
              Text(
                'Skills & horses to follow',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppTokens.spaceXs),
              SwitchListTile(
                key: const Key('resourceNotifIncludeMySkills'),
                contentPadding: EdgeInsets.zero,
                value: _prefs.includeMyLearningSkills,
                onChanged: _saving
                    ? null
                    : (val) => _savePreferences(
                        appState,
                        _prefs.copyWith(includeMyLearningSkills: val),
                      ),
                title: const Text('My learning skills'),
                subtitle: Text(
                  'Include skills marked as Learning on your rider profile.',
                  style: theme.textTheme.bodySmall?.copyWith(color: secondary),
                ),
              ),
              const SizedBox(height: AppTokens.spaceSm),
              Text(
                'Include horses (optional)',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Choose individual horses whose training progress you are '
                'authorized to view.',
                style: theme.textTheme.bodySmall?.copyWith(color: secondary),
              ),
              const SizedBox(height: AppTokens.spaceXs),
              if (horses.isEmpty)
                Text(
                  'No active horses on your profile yet.',
                  style: theme.textTheme.bodySmall?.copyWith(color: secondary),
                )
              else
                for (final horse in horses)
                  CheckboxListTile(
                    key: Key('includeHorse_${horse.id}'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _prefs.selectedHorseIds.contains(horse.id),
                    onChanged: _saving
                        ? null
                        : (checked) {
                            final nextSet = _prefs.selectedHorseIds.toSet();
                            if (checked ?? false) {
                              nextSet.add(horse.id);
                            } else {
                              nextSet.remove(horse.id);
                            }
                            _savePreferences(
                              appState,
                              _prefs.copyWith(
                                selectedHorseIds: nextSet.toList(),
                              ),
                            );
                          },
                    title: Text(horse.name),
                    subtitle: Text(
                      horse.roleLabel,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: secondary,
                      ),
                    ),
                  ),
              if (!_prefs.hasAnyScope) ...[
                const SizedBox(height: AppTokens.spaceXs),
                Text(
                  'Select My learning skills or at least one horse to receive '
                  'matches.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
            if (_errorMessage != null) ...[
              const SizedBox(height: AppTokens.spaceSm),
              Text(
                _errorMessage!,
                key: const Key('resourceNotifErrorText'),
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
