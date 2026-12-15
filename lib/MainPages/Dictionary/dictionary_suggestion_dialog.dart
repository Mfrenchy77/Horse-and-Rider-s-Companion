// ignore_for_file: lines_longer_than_80_chars

import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_contribution_auth.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_diff.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_media.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_repository.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/dictionary_submit_controls.dart';
import 'package:horseandriderscompanion/Theme/app_design_system.dart';

class DictionarySuggestionDialog extends StatefulWidget {
  const DictionarySuggestionDialog({
    super.key,
    required this.repository,
    this.entry,
    this.availableCategories = const [],
    this.mediaStorage,
    this.pickImages,
  });

  final DictionaryRepository repository;
  final DictionaryEntry? entry;
  final List<String> availableCategories;
  final MediaStorageRepository? mediaStorage;
  final DictionaryMultiImagePicker? pickImages;

  @override
  State<DictionarySuggestionDialog> createState() =>
      _DictionarySuggestionDialogState();
}

class _DictionarySuggestionDialogState
    extends State<DictionarySuggestionDialog> {
  final _form = GlobalKey<FormState>();
  late final _term = TextEditingController(text: widget.entry?.term);
  final _customCategory = TextEditingController();
  final _reason = TextEditingController();
  final _name = TextEditingController();
  final _structuredControllers = <String, TextEditingController>{};
  late DictionaryStructuredFields _baseFields = widget.entry != null
      ? DictionaryStructuredFields.fromEntry(widget.entry!)
      : const DictionaryStructuredFields();
  String _id = DictionaryRepository.newSubmissionId();
  final _selectedCategories = <String>{};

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
  bool _reviewingChanges = false;
  bool _initializedIdentity = false;
  String? _lastIdentityUid;
  bool? _lastCanContribute;
  int _identityEpoch = 0;

  bool get _isImprovementMode => widget.entry != null;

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
    _id = DictionaryRepository.newSubmissionId();
    _done = false;
    _reviewingChanges = false;
    _term.text = widget.entry?.term ?? '';
    _customCategory.clear();
    _reason.clear();
    _name.clear();
    _selectedCategories.clear();
    _baseFields = widget.entry != null
        ? DictionaryStructuredFields.fromEntry(widget.entry!)
        : const DictionaryStructuredFields();
    for (final spec in DictionaryStructuredFields.specs) {
      _structuredControllers[spec.key]?.text = _isImprovementMode
          ? _baseFields.displayTextFor(spec.key)
          : '';
    }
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
  void initState() {
    super.initState();
    for (final spec in DictionaryStructuredFields.specs) {
      _structuredControllers[spec.key] = TextEditingController(
        text: _isImprovementMode ? _baseFields.displayTextFor(spec.key) : '',
      );
    }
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
  void dispose() {
    if (!_done) {
      _cleanupTempUploads();
    }
    for (final img in _images) {
      img.dispose();
    }
    _term.dispose();
    _customCategory.dispose();
    _reason.dispose();
    _name.dispose();
    for (final controller in _structuredControllers.values) {
      controller.dispose();
    }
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

  DictionaryStructuredFields _currentProposedFields() {
    return DictionaryStructuredFields(
      definition: _structuredControllers['definition']?.text.trim() ?? '',
      explanation: _structuredControllers['explanation']?.text.trim() ?? '',
      usage: _structuredControllers['usage']?.text.trim() ?? '',
      regionalUsage: _structuredControllers['regionalUsage']?.text.trim() ?? '',
      examples: DictionaryStructuredFields.normalizeLines(
        (_structuredControllers['examples']?.text ?? '').split('\n'),
      ),
      synonyms: DictionaryStructuredFields.normalizeLines(
        (_structuredControllers['synonyms']?.text ?? '').split('\n'),
      ),
    );
  }

  List<String> _resolvedCategories() {
    final merged = <String>{
      ..._selectedCategories,
      ..._customCategory.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty),
    };
    return merged.take(6).toList();
  }

  String _cleanError(Object error) {
    final raw = error.toString();
    return raw.startsWith('Bad state: ') ? raw.substring(11) : raw;
  }

  void _openReviewChanges() {
    if (!_form.currentState!.validate()) return;
    final proposed = _currentProposedFields();
    final changed = proposed.changedKeysAgainst(_baseFields);
    if (changed.isEmpty && _images.isEmpty) {
      _errorNotifier.value =
          'Edit at least one field before reviewing changes.';
      return;
    }
    _errorNotifier.value = null;
    setState(() => _reviewingChanges = true);
  }

  Future<void> _submit() async {
    if (_phaseNotifier.value != DictionarySubmissionPhase.editing ||
        _uploadBusyNotifier.value) {
      return;
    }
    if (!_reviewingChanges && !(_form.currentState?.validate() ?? true)) {
      return;
    }
    if (_images.any((img) => !img.isReady)) {
      _errorNotifier.value =
          'Wait for image uploads to finish or remove failed images first.';
      return;
    }
    if (_images.isNotEmpty && !_rightsConfirmedNotifier.value) {
      _errorNotifier.value =
          'Please confirm image permissions and review expectations first.';
      return;
    }

    final identity = DictionaryContributorIdentity.read(context);
    final fallbackName = _name.text.trim();
    final submittedImages = _images
        .map((img) => img.toSubmissionMap())
        .toList();
    final reasonText = _reason.text.trim();
    final consent = _recognitionConsentNotifier.value;
    late final Map<String, dynamic> payload;

    if (_isImprovementMode) {
      final entry = widget.entry!;
      final proposed = _currentProposedFields();
      final changed = proposed.changedKeysAgainst(_baseFields);
      if (changed.isEmpty && submittedImages.isEmpty) {
        _errorNotifier.value = 'Modify at least one field before submitting.';
        return;
      }
      payload = {
        'submissionId': _id,
        'term': entry.term,
        'proposal': changed.isEmpty
            ? 'Contributed ${submittedImages.length} educational '
                  '${submittedImages.length == 1 ? 'image' : 'images'}.'
            : proposed.summaryAgainst(_baseFields, reason: reasonText),
        'kind': changed.isEmpty && submittedImages.isNotEmpty
            ? 'image_contribution'
            : 'correction',
        'termId': entry.id,
        'baseRevision': entry.publishedRevision,
        'baseFields': _baseFields.toMap(),
        if (changed.isNotEmpty) 'proposedFields': proposed.toMap(),
        if (submittedImages.isNotEmpty) 'submittedImages': submittedImages,
        if (submittedImages.isNotEmpty) 'rightsConfirmed': true,
        if (reasonText.isNotEmpty) 'reason': reasonText,
        'recognitionConsent': consent,
        if (consent &&
            !identity.hasSuitablePublicName &&
            fallbackName.isNotEmpty)
          'publicName': fallbackName,
        'website': '',
      };
    } else {
      final proposed = _currentProposedFields();
      final categories = _resolvedCategories();
      payload = {
        'submissionId': _id,
        'term': _term.text.trim(),
        'proposal': proposed.definition,
        'kind': 'new_term',
        'termId': '',
        'proposedFields': proposed.toMap(),
        if (categories.isNotEmpty) 'categories': categories,
        if (submittedImages.isNotEmpty) 'submittedImages': submittedImages,
        if (submittedImages.isNotEmpty) 'rightsConfirmed': true,
        if (reasonText.isNotEmpty) 'reason': reasonText,
        'recognitionConsent': consent,
        if (consent &&
            !identity.hasSuitablePublicName &&
            fallbackName.isNotEmpty)
          'publicName': fallbackName,
        'website': '',
      };
    }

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

  Widget _buildAttributionSection(DictionaryContributorIdentity identity) {
    final attributionListenable = Listenable.merge([
      _rightsConfirmedNotifier,
      _recognitionConsentNotifier,
      _errorNotifier,
      _phaseNotifier,
    ]);
    return ListenableBuilder(
      listenable: attributionListenable,
      builder: (context, _) => DictionaryContributorAttributionSection(
        identity: identity,
        requireRightsConfirmation: _images.isNotEmpty,
        rightsConfirmed: _rightsConfirmedNotifier.value,
        onRightsChanged: (value) => _rightsConfirmedNotifier.value = value,
        recognitionConsent: _recognitionConsentNotifier.value,
        onRecognitionConsentChanged: (value) =>
            _recognitionConsentNotifier.value = value,
        publicNameController: _name,
        busy: _phaseNotifier.value == DictionarySubmissionPhase.submitting,
        errorText: _errorNotifier.value,
      ),
    );
  }

  Widget _buildPublishedReferenceCard(
    BuildContext context,
    DictionaryEntry entry,
  ) {
    final secondaryColor = AppTokens.secondaryTextColor(context);
    final synonyms = entry.strings('synonyms');
    final examples = entry.strings('examples');
    final usage = entry.text('usage');
    final regional = entry.text('regionalUsage');

    Widget row(String label, String text) {
      if (text.trim().isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: secondaryColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(text, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      );
    }

    return Container(
      key: const Key('dictionaryCurrentPublishedCard'),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.4),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Current published definition · ${entry.term}',
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (entry.publishedRevision > 0)
                AppStatusBadge(
                  label: 'Rev ${entry.publishedRevision}',
                  tone: AppStatusTone.info,
                ),
            ],
          ),
          row('Short definition', entry.definition),
          row('Detailed explanation', entry.explanation),
          row('Discipline & general usage', usage),
          row('Regional usage', regional),
          if (examples.isNotEmpty) row('Examples', examples.join('\n')),
          if (synonyms.isNotEmpty) row('Synonyms', synonyms.join(' · ')),
        ],
      ),
    );
  }

  Widget _buildImprovementEditor(
    BuildContext context,
    DictionaryContributorIdentity identity,
  ) {
    final secondaryColor = AppTokens.secondaryTextColor(context);
    final entry = widget.entry!;

    return Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'Edit the wording directly below. Unchanged fields stay as '
              'published, and you can review highlighted changes before '
              'submitting.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: secondaryColor),
            ),
          ),
          _buildPublishedReferenceCard(context, entry),
          for (final spec in DictionaryStructuredFields.specs)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextFormField(
                key: Key('suggestionField_${spec.key}'),
                controller: _structuredControllers[spec.key],
                maxLength: spec.maxLength,
                minLines: spec.minLines,
                maxLines: spec.maxLines,
                decoration: InputDecoration(
                  labelText: spec.isList
                      ? '${spec.label} (one per line)'
                      : spec.label,
                ),
                validator: (value) {
                  final trimmed = value?.trim() ?? '';
                  if (spec.requiredField && trimmed.isEmpty) {
                    return 'Short definition cannot be empty.';
                  }
                  if (RegExp(
                    r'[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}',
                    caseSensitive: false,
                  ).hasMatch(trimmed)) {
                    return 'Do not include email addresses in public wording.';
                  }
                  return null;
                },
              ),
            ),
          TextFormField(
            key: const Key('suggestionReasonField'),
            controller: _reason,
            maxLength: 2000,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Why are you suggesting this change? (optional)',
              hintText:
                  'Share discipline context, clarity improvements, or sources.',
            ),
          ),
          const SizedBox(height: 12),
          DictionaryImagePickerSection(
            key: ValueKey(
              'suggestionImgPicker_imp_${identity.uid}_$_identityEpoch',
            ),
            uid: identity.uid,
            submissionId: _id,
            items: _images,
            mediaStorage: widget.mediaStorage,
            pickImages: widget.pickImages,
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
          const SizedBox(height: 10),
          _buildAttributionSection(identity),
        ],
      ),
    );
  }

  Widget _buildReviewChangesStep(
    BuildContext context,
    DictionaryContributorIdentity identity,
  ) {
    final secondaryColor = AppTokens.secondaryTextColor(context);
    final proposed = _currentProposedFields();
    final changedKeys = proposed.changedKeysAgainst(_baseFields);
    final unchangedCount =
        DictionaryStructuredFields.specs.length - changedKeys.length;
    final reasonText = _reason.text.trim();
    final consent = _recognitionConsentNotifier.value;
    final proposedCredit = identity.hasSuitablePublicName
        ? identity.resolvedPublicDisplayName
        : DictionaryContributorIdentity.sanitizePublicDisplayName(
            _name.text,
            uid: identity.uid,
          );

    return Column(
      key: const Key('dictionaryReviewChangesView'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        const DictionaryDiffLegend(),
        for (final key in changedKeys)
          DictionaryFieldDiffCard(
            fieldKey: key,
            label: DictionaryStructuredFields.labelForKey(key),
            oldText: _baseFields.displayTextFor(key),
            proposedText: proposed.displayTextFor(key),
          ),
        if (_images.isNotEmpty)
          Text(
            'Attached ${_images.length} educational '
            '${_images.length == 1 ? 'image' : 'images'} for editorial review.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        if (unchangedCount > 0)
          Text(
            '$unchangedCount unchanged ${unchangedCount == 1 ? 'field' : 'fields'} '
            'will remain exactly as currently published.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: secondaryColor),
          ),
        if (reasonText.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(
                  'Why you are suggesting this change',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: secondaryColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(reasonText),
              ],
            ),
          ),
        Text(
          consent && proposedCredit.isNotEmpty
              ? 'Public credit if approved: $proposedCredit'
              : consent
              ? 'Public credit requested (no display name set — will publish '
                    'without public credit)'
              : 'Public credit: None (private submission)',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: secondaryColor),
        ),
        ValueListenableBuilder<String?>(
          valueListenable: _errorNotifier,
          builder: (context, error, _) {
            if (error == null) return const SizedBox.shrink();
            return Text(
              error,
              key: const Key('dictionaryContributionError'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            );
          },
        ),
      ],
    );
  }

  Widget _buildNewTermForm(
    BuildContext context,
    DictionaryContributorIdentity identity,
  ) {
    final secondaryColor = AppTokens.secondaryTextColor(context);
    final categoryOptions = widget.availableCategories.isNotEmpty
        ? widget.availableCategories
        : const ['Foundations', 'Gaits', 'Groundwork', 'Anatomy', 'Safety'];

    return Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            'Propose a new horsemanship term with plain-language context '
            'applicable across disciplines.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: secondaryColor),
          ),
          TextFormField(
            key: const Key('newTermField_term'),
            controller: _term,
            maxLength: 120,
            decoration: const InputDecoration(labelText: 'Term'),
            validator: (value) {
              final trimmed = value?.trim() ?? '';
              if (trimmed.isEmpty) return 'Enter a term.';
              if (RegExp(
                r'[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}',
                caseSensitive: false,
              ).hasMatch(trimmed)) {
                return 'Do not include email addresses.';
              }
              return null;
            },
          ),
          TextFormField(
            key: const Key('newTermField_definition'),
            controller: _structuredControllers['definition'],
            maxLength: 500,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Short definition',
              hintText: 'Clear, plain-language definition',
            ),
            validator: (value) {
              final trimmed = value?.trim() ?? '';
              if (trimmed.isEmpty) return 'Enter a short definition.';
              if (RegExp(
                r'[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}',
                caseSensitive: false,
              ).hasMatch(trimmed)) {
                return 'Do not include email addresses.';
              }
              return null;
            },
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text(
                'Category (optional)',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final category in categoryOptions)
                    FilterChip(
                      key: Key('newTermCategoryChip_$category'),
                      label: Text(category),
                      selected: _selectedCategories.contains(category),
                      onSelected: (selected) => setState(() {
                        if (selected) {
                          _selectedCategories.add(category);
                        } else {
                          _selectedCategories.remove(category);
                        }
                      }),
                    ),
                ],
              ),
              TextFormField(
                key: const Key('newTermField_category'),
                controller: _customCategory,
                decoration: const InputDecoration(
                  labelText: 'Additional category (optional)',
                  hintText: 'Or type another category, comma-separated',
                ),
              ),
            ],
          ),
          for (final spec in DictionaryStructuredFields.specs.where(
            (s) => s.key != 'definition',
          ))
            TextFormField(
              key: Key('newTermField_${spec.key}'),
              controller: _structuredControllers[spec.key],
              maxLength: spec.maxLength,
              minLines: spec.minLines,
              maxLines: spec.maxLines,
              decoration: InputDecoration(
                labelText: spec.isList
                    ? '${spec.label} (one per line, optional)'
                    : '${spec.label} (optional)',
              ),
              validator: (value) {
                final trimmed = value?.trim() ?? '';
                if (RegExp(
                  r'[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}',
                  caseSensitive: false,
                ).hasMatch(trimmed)) {
                  return 'Do not include email addresses in public wording.';
                }
                return null;
              },
            ),
          DictionaryImagePickerSection(
            key: ValueKey(
              'suggestionImgPicker_new_${identity.uid}_$_identityEpoch',
            ),
            uid: identity.uid,
            submissionId: _id,
            items: _images,
            mediaStorage: widget.mediaStorage,
            pickImages: widget.pickImages,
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
            key: const Key('suggestionReasonField'),
            controller: _reason,
            maxLength: 2000,
            minLines: 2,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Notes or references for editors (optional)',
            ),
          ),
          _buildAttributionSection(identity),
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
        key: const Key('dictionarySuggestionSuccess'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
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
              const Expanded(
                child: Text(
                  'Your contribution has been submitted for editorial review.',
                ),
              ),
            ],
          ),
          Text(
            'Linked privately to your account so you can follow its '
            'review status in My Contributions. Your email address '
            'is never shown publicly.',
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
    final editableContent = !identity.canContribute
        ? null
        : _isImprovementMode
        ? (_reviewingChanges
              ? _buildReviewChangesStep(context, identity)
              : _buildImprovementEditor(context, identity))
        : _buildNewTermForm(context, identity);
    final actionListenable = Listenable.merge([
      _phaseNotifier,
      _uploadBusyNotifier,
    ]);

    return ValueListenableBuilder<DictionarySubmissionPhase>(
      valueListenable: _phaseNotifier,
      builder: (context, phase, _) {
        final isSubmitting = phase == DictionarySubmissionPhase.submitting;
        final isSubmitted = phase == DictionarySubmissionPhase.submitted;
        final titleText = isSubmitted
            ? 'Thank you'
            : _isImprovementMode
            ? (_reviewingChanges
                  ? 'Review Changes · ${widget.entry!.term}'
                  : 'Suggest an Improvement · ${widget.entry!.term}')
            : 'Suggest a New Term';

        return PopScope(
          canPop: !isSubmitting,
          child: AppGlassDialog(
            maxWidth: _isImprovementMode ? 680 : 620,
            title: Text(titleText),
            content: !identity.canContribute
                ? DictionaryContributionAuthPrompt(
                    identity: identity,
                    contributionLabel: _isImprovementMode
                        ? 'suggest improvements to the Dictionary'
                        : 'suggest a new Dictionary term',
                  )
                : isSubmitted
                ? _buildSuccessBody(context)
                : AbsorbPointer(
                    absorbing: isSubmitting,
                    child: Opacity(
                      opacity: isSubmitting ? 0.72 : 1.0,
                      child: editableContent,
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
                  key: const Key('dictionarySuggestionCloseButton'),
                  autofocus: true,
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                )
              else ...[
                Tooltip(
                  message: isSubmitting
                      ? 'Submitting your contribution…'
                      : 'Cancel suggestion',
                  child: TextButton(
                    onPressed: isSubmitting
                        ? null
                        : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ),
                if (_isImprovementMode && _reviewingChanges)
                  ListenableBuilder(
                    listenable: actionListenable,
                    builder: (context, _) {
                      final busy =
                          _phaseNotifier.value ==
                              DictionarySubmissionPhase.submitting ||
                          _uploadBusyNotifier.value;
                      return OutlinedButton(
                        key: const Key('dictionaryBackToEditingButton'),
                        onPressed: busy
                            ? null
                            : () => setState(() => _reviewingChanges = false),
                        child: const Text('Back to editing'),
                      );
                    },
                  ),
                if (_isImprovementMode && !_reviewingChanges)
                  ListenableBuilder(
                    listenable: actionListenable,
                    builder: (context, _) {
                      final busy =
                          _phaseNotifier.value ==
                              DictionarySubmissionPhase.submitting ||
                          _uploadBusyNotifier.value;
                      return OutlinedButton(
                        key: const Key('dictionaryReviewChangesButton'),
                        onPressed: busy ? null : _openReviewChanges,
                        child: const Text('Review Changes'),
                      );
                    },
                  ),
                ListenableBuilder(
                  listenable: actionListenable,
                  builder: (context, _) => DictionaryStableSubmitButton(
                    buttonKey: const Key('dictionarySubmitSuggestionButton'),
                    idleLabel: 'Submit suggestion',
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
