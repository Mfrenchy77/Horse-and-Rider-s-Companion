// ignore_for_file: lines_longer_than_80_chars

import 'dart:typed_data';

import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_contribution_auth.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_media.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_submit_controls.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

/// Streamlined dialog allowing verified community members to contribute up to
/// 3 educational images (with optional captions & explanations) to an existing
/// Dictionary entry without needing any wording changes.
class DictionaryImageContributionDialog extends StatefulWidget {
  const DictionaryImageContributionDialog({
    super.key,
    required this.repository,
    required this.entry,
    this.mediaStorage,
    this.pickImages,
    this.processImage,
  });

  final DictionaryRepository repository;
  final DictionaryEntry entry;
  final MediaStorageRepository? mediaStorage;
  final DictionaryMultiImagePicker? pickImages;
  final Future<ProcessedDictionaryImage> Function({
    required Uint8List bytes,
    required String fileName,
  })?
  processImage;

  @override
  State<DictionaryImageContributionDialog> createState() =>
      _DictionaryImageContributionDialogState();
}

class _DictionaryImageContributionDialogState
    extends State<DictionaryImageContributionDialog> {
  final _form = GlobalKey<FormState>();
  final _noteController = TextEditingController();
  final _publicNameController = TextEditingController();
  String _submissionId = DictionaryRepository.newSubmissionId();

  final _phaseNotifier = ValueNotifier<DictionarySubmissionPhase>(
    DictionarySubmissionPhase.editing,
  );
  final _uploadBusyNotifier = ValueNotifier<bool>(false);
  final _rightsConfirmedNotifier = ValueNotifier<bool>(false);
  final _recognitionConsentNotifier = ValueNotifier<bool>(false);
  final _errorNotifier = ValueNotifier<String?>(null);

  List<CommunityPendingImage> _images = [];
  MediaStorageRepository? _resolvedStorage;
  bool _done = false;
  bool _initializedIdentity = false;
  String? _lastIdentityUid;
  bool? _lastCanContribute;
  int _identityEpoch = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      runAfterRouteTransition(context, () {
        if (!mounted) return;
        if (DictionaryContributorIdentity.read(context).canContribute) {
          widget.repository.warmUpSubmissionVerification();
        }
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolvedStorage ??=
        widget.mediaStorage ?? context.read<MediaStorageRepository?>();
    final identity = DictionaryContributorIdentity.watch(context);
    if (!_initializedIdentity) {
      _initializedIdentity = true;
      _lastIdentityUid = identity.uid;
      _lastCanContribute = identity.canContribute;
    } else if (_lastIdentityUid != identity.uid ||
        _lastCanContribute != identity.canContribute) {
      _resetForIdentityChange(identity);
    }
  }

  void _resetForIdentityChange(DictionaryContributorIdentity identity) {
    _lastIdentityUid = identity.uid;
    _lastCanContribute = identity.canContribute;
    _identityEpoch += 1;
    if (!_done) {
      _cleanupTempUploads();
    }
    for (final img in _images) {
      img.dispose();
    }
    _images = [];
    _submissionId = DictionaryRepository.newSubmissionId();
    _done = false;
    _noteController.clear();
    _publicNameController.clear();
    _uploadBusyNotifier.value = false;
    _rightsConfirmedNotifier.value = false;
    _recognitionConsentNotifier.value = false;
    _errorNotifier.value = null;
    _phaseNotifier.value = DictionarySubmissionPhase.editing;
    FocusManager.instance.primaryFocus?.unfocus();
    if (identity.canContribute) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (DictionaryContributorIdentity.read(context).canContribute) {
          widget.repository.warmUpSubmissionVerification();
        }
      });
    }
  }

  @override
  void dispose() {
    if (!_done) {
      _cleanupTempUploads();
    }
    for (final img in _images) {
      img.dispose();
    }
    _noteController.dispose();
    _publicNameController.dispose();
    _phaseNotifier.dispose();
    _uploadBusyNotifier.dispose();
    _rightsConfirmedNotifier.dispose();
    _recognitionConsentNotifier.dispose();
    _errorNotifier.dispose();
    super.dispose();
  }

  void _cleanupTempUploads() {
    final storage = _resolvedStorage ?? widget.mediaStorage;
    if (storage == null) return;
    for (final img in _images) {
      final url = img.uploadedUrl;
      if (url != null && url.isNotEmpty) {
        storage.deleteByUrl(url).catchError((_) {});
      }
    }
  }

  String _cleanError(Object error) {
    final raw = error.toString();
    return raw.startsWith('Bad state: ') ? raw.substring(11) : raw;
  }

  Future<void> _submit() async {
    if (_phaseNotifier.value != DictionarySubmissionPhase.editing ||
        _uploadBusyNotifier.value) {
      return;
    }
    if (!(_form.currentState?.validate() ?? true)) return;
    if (_images.isEmpty) {
      _errorNotifier.value = 'Attach at least one image before submitting.';
      return;
    }
    if (_images.any((img) => !img.isReady)) {
      _errorNotifier.value =
          'Wait for uploads to finish or remove/retry failed images first.';
      return;
    }
    if (!_rightsConfirmedNotifier.value) {
      _errorNotifier.value =
          'Please confirm image permissions and review expectations first.';
      return;
    }

    final identity = DictionaryContributorIdentity.read(context);
    final fallbackName = _publicNameController.text.trim();
    final note = _noteController.text.trim();
    final recognitionConsent = _recognitionConsentNotifier.value;
    final submittedImages = _images.map((e) => e.toSubmissionMap()).toList();
    final payload = <String, dynamic>{
      'submissionId': _submissionId,
      'term': widget.entry.term,
      'termId': widget.entry.id,
      'kind': 'image_contribution',
      if (note.isNotEmpty) 'reason': note,
      'submittedImages': submittedImages,
      'rightsConfirmed': true,
      'recognitionConsent': recognitionConsent,
      if (recognitionConsent &&
          !identity.hasSuitablePublicName &&
          fallbackName.isNotEmpty)
        'publicName': fallbackName,
      'website': '',
    };

    // Show submitting state synchronously before yielding a frame for App Check
    // and network work so the button responds on pointer-up.
    final submitUid = identity.uid;
    final submitEpoch = _identityEpoch;
    _errorNotifier.value = null;
    _phaseNotifier.value = DictionarySubmissionPhase.submitting;
    await yieldForPaintedFrame();
    if (!mounted ||
        _identityEpoch != submitEpoch ||
        DictionaryContributorIdentity.read(context).uid != submitUid) {
      return;
    }

    try {
      await widget.repository.call('submitDictionarySuggestion', payload);
      if (!mounted ||
          _identityEpoch != submitEpoch ||
          DictionaryContributorIdentity.read(context).uid != submitUid) {
        return;
      }
      _done = true;
      FocusManager.instance.primaryFocus?.unfocus();
      _phaseNotifier.value = DictionarySubmissionPhase.submitted;
    } catch (error) {
      if (!mounted ||
          _identityEpoch != submitEpoch ||
          DictionaryContributorIdentity.read(context).uid != submitUid) {
        return;
      }
      _errorNotifier.value = _cleanError(error);
      _phaseNotifier.value = DictionarySubmissionPhase.editing;
    }
  }

  Widget _buildEditableForm(DictionaryContributorIdentity identity) {
    final secondaryColor = AppTokens.secondaryTextColor(context);
    final attributionListenable = Listenable.merge([
      _rightsConfirmedNotifier,
      _recognitionConsentNotifier,
      _errorNotifier,
      _phaseNotifier,
    ]);

    return Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            'Share clear photographs, diagrams, or illustrations '
            'that help horsemen and riders visualize '
            '${widget.entry.term}. Up to 3 images per submission.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: secondaryColor),
          ),
          DictionaryImagePickerSection(
            key: ValueKey('imageContribPicker_${identity.uid}_$_identityEpoch'),
            uid: identity.uid,
            submissionId: _submissionId,
            items: _images,
            mediaStorage: widget.mediaStorage,
            pickImages: widget.pickImages,
            processImage: widget.processImage,
            onItemsChanged: (next) {
              final capturedEpoch = _identityEpoch;
              if (!mounted || _identityEpoch != capturedEpoch) return;
              setState(() => _images = next);
            },
            onBusyChanged: (isBusy) {
              if (isBusy != _uploadBusyNotifier.value) {
                _uploadBusyNotifier.value = isBusy;
              }
            },
          ),
          TextFormField(
            key: const Key('imageContributionNoteField'),
            controller: _noteController,
            maxLength: 2000,
            minLines: 2,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Notes for editors (optional)',
              hintText:
                  'Discipline context, angle, or what is helpful to verify',
            ),
          ),
          ListenableBuilder(
            listenable: attributionListenable,
            builder: (context, _) => DictionaryContributorAttributionSection(
              identity: identity,
              requireRightsConfirmation: true,
              rightsConfirmed: _rightsConfirmedNotifier.value,
              onRightsChanged: (value) =>
                  _rightsConfirmedNotifier.value = value,
              recognitionConsent: _recognitionConsentNotifier.value,
              onRecognitionConsentChanged: (value) =>
                  _recognitionConsentNotifier.value = value,
              publicNameController: _publicNameController,
              busy: _phaseNotifier.value == DictionarySubmissionPhase.submitting,
              errorText: _errorNotifier.value,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessBody(BuildContext context) {
    final secondaryColor = AppTokens.secondaryTextColor(context);
    return Semantics(
      liveRegion: true,
      container: true,
      child: Column(
        key: const Key('dictionaryImageContributionSuccess'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            spacing: 10,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.check_circle_outline,
                color: AppTokens.accentColor(context),
                size: 22,
              ),
              Expanded(
                child: Text(
                  'Submitted ${_images.length} '
                  '${_images.length == 1 ? 'image' : 'images'} for '
                  'editorial review on ${widget.entry.term}.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
          Text(
            'Images stay private until an administrator reviews them '
            'for clarity and accuracy. You can check your progress '
            'anytime in My Contributions.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: secondaryColor),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final identity = DictionaryContributorIdentity.watch(context);
    final editableForm = identity.canContribute
        ? _buildEditableForm(identity)
        : null;
    final submitButtonListenable = Listenable.merge([
      _phaseNotifier,
      _uploadBusyNotifier,
    ]);

    return ValueListenableBuilder<DictionarySubmissionPhase>(
      valueListenable: _phaseNotifier,
      builder: (context, phase, _) {
        final isSubmitting = phase == DictionarySubmissionPhase.submitting;
        final isSubmitted = phase == DictionarySubmissionPhase.submitted;

        return PopScope(
          canPop: !isSubmitting,
          child: AppGlassDialog(
            maxWidth: 640,
            title: Text(
              isSubmitted
                  ? 'Thank you'
                  : 'Contribute Images · ${widget.entry.term}',
            ),
            content: !identity.canContribute
                ? DictionaryContributionAuthPrompt(
                    identity: identity,
                    contributionLabel:
                        'contribute educational images to the Dictionary',
                  )
                : isSubmitted
                ? _buildSuccessBody(context)
                : AbsorbPointer(
                    absorbing: isSubmitting,
                    child: Opacity(
                      opacity: isSubmitting ? 0.72 : 1.0,
                      child: editableForm,
                    ),
                  ),
            actions: [
              if (!identity.canContribute)
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                )
              else if (isSubmitted)
                FilledButton(
                  key: const Key('dictionaryContributionCloseButton'),
                  autofocus: true,
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                )
              else ...[
                Tooltip(
                  message: isSubmitting
                      ? 'Submitting your contribution…'
                      : 'Cancel image contribution',
                  child: TextButton(
                    onPressed: isSubmitting
                        ? null
                        : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ),
                ListenableBuilder(
                  listenable: submitButtonListenable,
                  builder: (context, _) => DictionaryStableSubmitButton(
                    buttonKey: const Key('submitImageContributionButton'),
                    idleLabel: 'Submit for review',
                    isUploading: _uploadBusyNotifier.value,
                    isSubmitting:
                        _phaseNotifier.value ==
                        DictionarySubmissionPhase.submitting,
                    onPressed: _submit,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
