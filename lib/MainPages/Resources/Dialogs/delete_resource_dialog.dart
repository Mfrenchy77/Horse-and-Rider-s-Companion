import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:horseandriderscompanion/Animations/app_dialog.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/MainPages/Resources/resources_page.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// The row can disappear on a Firestore snapshot before the write returns.
/// Use the enclosing messenger and route instead of the row after that point.
Future<void> confirmResourceDeletion(
  BuildContext context, {
  required Resource resource,
  required bool fromDetails,
}) async {
  final cubit = context.read<AppCubit>();
  if (!cubit.canDeleteResource(resource)) return;
  final requestingUid = cubit.state.user.id;
  final messenger = ScaffoldMessenger.of(context);
  final route = ModalRoute.of(context);
  final router = GoRouter.maybeOf(context);
  final deleted = await showAppGlassDialog<bool>(
    context: context,
    builder: (_) => _DeleteResourceDialog(
      resource: resource,
      cubit: cubit,
      requestingUid: requestingUid,
    ),
  );
  if (deleted != true ||
      cubit.isClosed ||
      cubit.state.user.id != requestingUid) {
    return;
  }
  if (fromDetails && (route?.isCurrent ?? false)) {
    cubit.resetFromResource();
    router?.goNamed(ResourcesPage.name);
  }
  if (messenger.mounted) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Resource deleted.')));
  }
}

class _DeleteResourceDialog extends StatefulWidget {
  const _DeleteResourceDialog({
    required this.resource,
    required this.cubit,
    required this.requestingUid,
  });

  final Resource resource;
  final AppCubit cubit;
  final String requestingUid;

  @override
  State<_DeleteResourceDialog> createState() => _DeleteResourceDialogState();
}

class _DeleteResourceDialogState extends State<_DeleteResourceDialog> {
  final _errorKey = GlobalKey();
  bool _busy = false;
  String? _error;

  Future<void> _delete() async {
    if (_busy) return;
    final cubit = widget.cubit;
    if (cubit.isClosed || cubit.state.user.id != widget.requestingUid) {
      Navigator.of(context).pop(false);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await cubit.deleteResource(widget.resource);
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = switch (error) {
          RepositoryException(kind: RepositoryFailureKind.permissionDenied) =>
            'You don’t have permission to delete this resource.',
          RepositoryException(kind: RepositoryFailureKind.unauthenticated) =>
            'Sign in again to delete this resource.',
          RepositoryException(kind: RepositoryFailureKind.unavailable) =>
            'Check your connection and try again.',
          _ => 'We couldn’t delete this resource. Please try again.',
        };
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final errorContext = _errorKey.currentContext;
        if (errorContext != null) Scrollable.ensureVisible(errorContext);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final resource = widget.resource;
    final name = resource.name?.trim();
    final title = name == null || name.isEmpty ? 'Untitled' : name;
    final links = resource.skillTreeIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .length;
    return PopScope<bool>(
      canPop: !_busy,
      child: AppGlassDialog(
        title: const Text('Delete resource?'),
        maxWidth: 440,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '“$title” and its comments and ratings will be removed '
              'for everyone.',
            ),
            if (links > 0) ...[
              const SizedBox(height: 12),
              Text(
                'This removes $links skill ${links == 1 ? 'link' : 'links'}. '
                'Skill progress and verifications will stay the same.',
              ),
            ],
            const SizedBox(height: 12),
            const Text('You can’t undo this.'),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Semantics(
                key: _errorKey,
                liveRegion: true,
                child: Text(
                  _error!,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ],
        ),
        actions: [
          AppOutlinedButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            label: 'Cancel',
          ),
          AppDestructiveButton(
            key: const Key('confirmResourceDelete'),
            onPressed: _busy ? null : _delete,
            label: _busy ? 'Deleting…' : 'Delete resource',
            icon: _busy ? null : Icons.delete_outline,
          ),
        ],
      ),
    );
  }
}
