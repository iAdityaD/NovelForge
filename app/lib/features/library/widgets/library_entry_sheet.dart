import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/library/library_status.dart';
import '../../../core/library/translated_language.dart';
import '../../../data/db/app_database.dart';
import '../../../data/repositories/library_repository.dart';
import '../../../ui/components/option_chips.dart';
import '../../../ui/components/site_avatar.dart';
import '../../../ui/components/title_cover.dart';
import '../../../ui/theme/tokens.dart';

/// What happened in the entry sheet.
typedef LibraryEntryResult = ({int titleId, bool migrated});

/// Adds a series to the library with its folder, language, progress, start
/// date, score and tags ([draft]), or edits those of library title
/// [titleId] (UI_UX.md, Add to library sheet). Returns the saved title, or
/// null when the user closed the sheet.
Future<LibraryEntryResult?> showLibraryEntrySheet(
  BuildContext context, {
  LibraryDraft? draft,
  int? titleId,
}) {
  assert((draft == null) != (titleId == null), 'Pass a draft or a title id');
  return showModalBottomSheet<LibraryEntryResult>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      maxChildSize: 0.95,
      builder: (context, scrollController) => _EntrySheet(
        draft: draft,
        titleId: titleId,
        scrollController: scrollController,
      ),
    ),
  );
}

enum _StartChoice { none, today, yesterday, picked }

class _EntrySheet extends ConsumerStatefulWidget {
  const _EntrySheet({
    required this.draft,
    required this.titleId,
    required this.scrollController,
  });

  final LibraryDraft? draft;
  final int? titleId;
  final ScrollController scrollController;

  @override
  ConsumerState<_EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends ConsumerState<_EntrySheet> {
  LibraryTitle? _existing;
  List<LibraryChapterInput> _chapters = const [];
  bool _loaded = false;
  List<LibraryTitle> _migrateCandidates = const [];

  LibraryStatus _status = LibraryStatus.reading;
  String? _language;
  ProgressChoice _progress = const ProgressUnchanged();
  bool _progressTouched = false;
  _StartChoice _start = _StartChoice.none;
  DateTime? _startedOn;
  int? _score;
  List<String> _tags = [];
  bool _saving = false;

  LibraryRepository get _library => ref.read(libraryRepositoryProvider);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final draft = widget.draft;
    LibraryTitle? existing;
    var chapters = draft?.chapters ?? const <LibraryChapterInput>[];
    if (draft != null) {
      existing = await _library.watchTitle(draft.host, draft.name).first;
    } else {
      existing = await _library.watchById(widget.titleId!).first;
    }
    if (existing != null && chapters.isEmpty) {
      chapters = [
        for (final chapter in await _library.watchChapters(existing.id).first)
          (url: chapter.url, label: chapter.label, number: chapter.number),
      ];
    }
    final candidates = draft == null || existing != null
        ? const <LibraryTitle>[]
        : await _library.search('', limit: 200);
    if (!mounted) return;
    setState(() {
      _existing = existing;
      _chapters = chapters;
      _migrateCandidates = candidates;
      _tags = [
        ...?(existing == null ? null : decodeTags(existing.tags)),
        ...?draft?.tags,
      ];
      _tags = decodeTags(encodeTags(_tags));
      if (existing != null) {
        _status = LibraryStatus.fromWire(existing.status);
        _language = existing.language;
        _score = existing.score;
        _startedOn = existing.startedOn;
        _start = _startedOn == null ? _StartChoice.none : _StartChoice.picked;
        final through = existing.readThroughUrl;
        if (through != null) _progress = ProgressReadThrough(through);
      }
      _loaded = true;
    });
  }

  String get _name => widget.draft?.name ?? _existing?.name ?? '';
  String get _host => widget.draft?.host ?? _existing?.host ?? '';

  // ---- Progress ----

  String? get _progressLabel => switch (_progress) {
    ProgressReadThrough(:final chapterUrl) =>
      _chapters.isNotEmpty && chapterUrl == _chapters.first.url
          ? null
          : _chapters
                .where((chapter) => chapter.url == chapterUrl)
                .firstOrNull
                ?.label,
    _ => null,
  };

  bool get _allRead => switch (_progress) {
    ProgressReadThrough(:final chapterUrl) =>
      _chapters.isNotEmpty && chapterUrl == _chapters.first.url,
    _ => false,
  };

  void _setProgress(ProgressChoice choice) => setState(() {
    _progress = choice;
    _progressTouched = true;
    // Marking everything as read usually means the series is done.
    if (_allRead && _status == LibraryStatus.reading) {
      _status = LibraryStatus.completed;
    }
  });

  Future<void> _pickChapter() async {
    final url = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        builder: (context, controller) => ListView(
          controller: controller,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.xl,
                0,
                Spacing.xl,
                Spacing.sm,
              ),
              child: Text(
                'Read up to',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final chapter in _chapters)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: Spacing.xl,
                ),
                title: Text(chapter.label),
                onTap: () => Navigator.pop(context, chapter.url),
              ),
          ],
        ),
      ),
    );
    if (url != null) _setProgress(ProgressReadThrough(url));
  }

  // ---- Start date ----

  void _setStart(_StartChoice choice, [DateTime? picked]) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    setState(() {
      _start = choice;
      _startedOn = switch (choice) {
        _StartChoice.none => null,
        _StartChoice.today => today,
        _StartChoice.yesterday => today.subtract(const Duration(days: 1)),
        _StartChoice.picked => picked,
      };
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _startedOn ?? now,
      firstDate: DateTime(1990),
      lastDate: now,
    );
    if (picked != null) _setStart(_StartChoice.picked, picked);
  }

  String get _startLabel {
    final date = _startedOn;
    if (_start != _StartChoice.picked || date == null) return 'Select';
    return MaterialLocalizations.of(context).formatShortDate(date);
  }

  // ---- Language, tags ----

  Future<void> _pickLanguage() async {
    final picked = await showModalBottomSheet<TranslatedLanguage>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        builder: (context, controller) => ListView(
          controller: controller,
          children: [
            for (final language in TranslatedLanguage.values)
              if (!TranslatedLanguage.common.contains(language))
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: Spacing.xl,
                  ),
                  title: Text(language.label),
                  trailing: language.code == _language
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.pop(context, language),
                ),
          ],
        ),
      ),
    );
    if (picked != null) setState(() => _language = picked.code);
  }

  Future<void> _addTag() async {
    final known = await _library.knownTags();
    if (!mounted) return;
    final tag = await showDialog<String>(
      context: context,
      builder: (context) => _TagDialog(
        suggestions: [
          for (final tag in known)
            if (!_tags.any((t) => t.toLowerCase() == tag.toLowerCase())) tag,
        ],
      ),
    );
    if (tag == null || tag.trim().isEmpty) return;
    setState(() => _tags = decodeTags(encodeTags([..._tags, tag])));
  }

  // ---- Migrate, save ----

  Future<void> _migrate() async {
    final draft = widget.draft;
    if (draft == null) return;
    final from = await showDialog<LibraryTitle>(
      context: context,
      builder: (context) => _MigrateDialog(titles: _migrateCandidates),
    );
    if (from == null || !mounted) return;
    final id = await _library.migrate(from.id, draft);
    if (mounted) Navigator.pop(context, (titleId: id, migrated: true));
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final details = (
      status: _status,
      language: _language,
      score: _score,
      startedOn: _startedOn,
      tags: _tags,
      progress: _progressTouched ? _progress : const ProgressUnchanged(),
    );
    final draft = widget.draft;
    final id = draft != null
        ? await _library.save(draft, details)
        : widget.titleId!;
    if (draft == null) await _library.setDetails(id, details);
    if (mounted) Navigator.pop(context, (titleId: id, migrated: false));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (!_loaded) return const SizedBox(height: 240);
    final existing = _existing;
    final draft = widget.draft;
    final adding = existing == null;
    final language = TranslatedLanguage.fromCode(_language);
    final otherLanguage =
        language != null && !TranslatedLanguage.common.contains(language);

    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: widget.scrollController,
            padding: const EdgeInsets.only(bottom: Spacing.lg),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Spacing.xl,
                  0,
                  Spacing.lg,
                  Spacing.sm,
                ),
                child: Text(
                  adding ? 'Add to library' : 'Library entry',
                  style: theme.textTheme.titleLarge,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Spacing.xl,
                  Spacing.xs,
                  Spacing.lg,
                  Spacing.sm,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 52,
                      height: 74,
                      child: existing != null
                          ? TitleCover(title: existing, width: 52)
                          : TitleCover.of(
                              name: _name,
                              host: _host,
                              coverUrl: draft?.coverUrl,
                              referer:
                                  draft?.coverReferer ??
                                  draft?.titleUrl ??
                                  'https://$_host/',
                              width: 52,
                            ),
                    ),
                    const SizedBox(width: Spacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: Spacing.xs),
                          Row(
                            children: [
                              SiteAvatar(host: _host, size: 18),
                              const SizedBox(width: Spacing.xs),
                              Flexible(
                                child: Text(
                                  _host,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (_migrateCandidates.isNotEmpty)
                      TextButton.icon(
                        onPressed: _migrate,
                        icon: const Icon(Icons.move_up_rounded, size: 18),
                        label: const Text('Migrate'),
                      ),
                  ],
                ),
              ),
              OptionChips<LibraryStatus>(
                label: 'Folder',
                options: LibraryStatus.values,
                labelOf: (status) => status.tabLabel,
                selected: _status,
                onSelected: (status) => setState(() => _status = status),
              ),
              OptionChips<String?>(
                label: 'Translated language',
                options: [
                  null,
                  for (final language in TranslatedLanguage.common)
                    language.code,
                ],
                labelOf: (code) =>
                    TranslatedLanguage.fromCode(code)?.label ?? 'None',
                selected: otherLanguage ? '' : _language,
                onSelected: (code) => setState(() => _language = code),
                extra: [
                  PickerChip(
                    label: 'Other',
                    value: otherLanguage ? language.label : null,
                    onPressed: _pickLanguage,
                  ),
                ],
              ),
              OptionSection(
                label: 'Progress',
                child: Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.sm,
                  children: [
                    ChoiceChip(
                      label: const Text('None'),
                      showCheckmark: false,
                      selected: _progress is! ProgressReadThrough,
                      onSelected: (_) => _setProgress(const ProgressNone()),
                    ),
                    ChoiceChip(
                      label: const Text('Mark all read'),
                      showCheckmark: false,
                      selected: _allRead,
                      onSelected: _chapters.isEmpty
                          ? null
                          : (_) => _setProgress(
                              ProgressReadThrough(_chapters.first.url),
                            ),
                    ),
                    PickerChip(
                      label: 'Read up to…',
                      value: _progressLabel,
                      onPressed: _chapters.isEmpty ? () {} : _pickChapter,
                    ),
                  ],
                ),
              ),
              OptionChips<_StartChoice>(
                label: 'Started',
                options: const [
                  _StartChoice.none,
                  _StartChoice.today,
                  _StartChoice.yesterday,
                ],
                labelOf: (choice) => switch (choice) {
                  _StartChoice.none => 'None',
                  _StartChoice.today => 'Today',
                  _StartChoice.yesterday => 'Yesterday',
                  _StartChoice.picked => '',
                },
                selected: _start,
                onSelected: _setStart,
                extra: [
                  PickerChip(
                    label: 'Select',
                    value: _start == _StartChoice.picked ? _startLabel : null,
                    onPressed: _pickDate,
                  ),
                ],
              ),
              OptionChips<int?>(
                label: 'Score',
                options: const [null, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10],
                labelOf: (score) => score == null ? 'None' : '$score',
                selected: _score,
                onSelected: (score) => setState(() => _score = score),
              ),
              OptionSection(
                label: 'Tags',
                child: Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.sm,
                  children: [
                    for (final tag in _tags)
                      InputChip(
                        label: Text(tag),
                        onDeleted: () => setState(
                          () => _tags = [
                            for (final t in _tags)
                              if (t != tag) t,
                          ],
                        ),
                        deleteButtonTooltipMessage: 'Remove $tag',
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add tag'),
                      onPressed: _addTag,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.xl,
              Spacing.sm,
              Spacing.xl,
              Spacing.lg,
            ),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: Icon(
                  adding ? Icons.library_add_rounded : Icons.check_rounded,
                ),
                label: Text(adding ? 'Add to ${_status.tabLabel}' : 'Save'),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TagDialog extends StatefulWidget {
  const _TagDialog({required this.suggestions});

  final List<String> suggestions;

  @override
  State<_TagDialog> createState() => _TagDialogState();
}

class _TagDialogState extends State<_TagDialog> {
  final TextEditingController _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _text.text.trim().toLowerCase();
    final matches = [
      for (final tag in widget.suggestions)
        if (query.isEmpty || tag.toLowerCase().contains(query)) tag,
    ].take(12);
    return AlertDialog(
      title: const Text('Add tag'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _text,
            autofocus: true,
            maxLength: 40,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(hintText: 'Tag'),
            onChanged: (_) => setState(() {}),
            onSubmitted: (value) => Navigator.pop(context, value),
          ),
          if (matches.isNotEmpty)
            Wrap(
              spacing: Spacing.sm,
              runSpacing: Spacing.sm,
              children: [
                for (final tag in matches)
                  ActionChip(
                    label: Text(tag),
                    onPressed: () => Navigator.pop(context, tag),
                  ),
              ],
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _text.text),
          child: const Text('Add'),
        ),
      ],
    );
  }
}

/// Picks the library title to move to this series' page.
class _MigrateDialog extends StatefulWidget {
  const _MigrateDialog({required this.titles});

  final List<LibraryTitle> titles;

  @override
  State<_MigrateDialog> createState() => _MigrateDialogState();
}

class _MigrateDialogState extends State<_MigrateDialog> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _query.trim().toLowerCase();
    final titles = [
      for (final title in widget.titles)
        if (query.isEmpty || title.name.toLowerCase().contains(query)) title,
    ];
    return AlertDialog(
      title: const Text('Migrate from'),
      contentPadding: const EdgeInsets.only(top: Spacing.md),
      content: SizedBox(
        width: double.maxFinite,
        height: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
              child: Text(
                'Move a library title to this site. Its folder, score, tags '
                'and progress come along.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.xl,
                Spacing.sm,
                Spacing.xl,
                Spacing.sm,
              ),
              child: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: 'Search library',
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final title in titles)
                    ListTile(
                      leading: SizedBox(
                        width: 32,
                        height: 46,
                        child: TitleCover(title: title, width: 32),
                      ),
                      title: Text(
                        title.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(title.host),
                      onTap: () => Navigator.pop(context, title),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
