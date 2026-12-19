import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/url/address_input.dart';
import '../../../data/repositories/bookmark_repository.dart';
import '../../../data/repositories/library_repository.dart';
import '../../../data/repositories/site_icon_repository.dart';
import '../../../ui/components/empty_state.dart';
import '../../../ui/components/site_icon.dart';
import '../../../ui/theme/tokens.dart';

/// Where a suggestion comes from.
enum SuggestionSource { bookmark, library }

/// Filter tabs of the search screen. No browsing history is kept (D35), so
/// suggestions come only from what the user saved.
enum SearchFilter {
  all('All'),
  bookmarks('Bookmarks'),
  library('Library');

  const SearchFilter(this.label);

  final String label;
}

/// A suggestion row in the search screen.
class AddressSuggestion {
  const AddressSuggestion({
    required this.url,
    required this.title,
    required this.source,
  });

  final String url;
  final String title;
  final SuggestionSource source;

  bool get isBookmark => source == SuggestionSource.bookmark;
}

/// Suggestions for [query] under [filter], without duplicate URLs.
///
/// "All" lists bookmarks first, then library titles; with an empty query
/// it shows nothing.
Future<List<AddressSuggestion>> loadAddressSuggestions(
  BookmarkRepository bookmarks,
  String query, {
  SearchFilter filter = SearchFilter.all,
  LibraryRepository? library,
}) async {
  final trimmed = query.trim().toLowerCase();
  Future<List<AddressSuggestion>> fromBookmarks() async => [
    for (final bookmark in await bookmarks.search(trimmed, limit: 40))
      AddressSuggestion(
        url: bookmark.url,
        title: bookmark.title,
        source: SuggestionSource.bookmark,
      ),
  ];
  Future<List<AddressSuggestion>> fromLibrary() async => library == null
      ? const []
      : [
          for (final title in await library.search(trimmed))
            AddressSuggestion(
              url:
                  title.lastChapterUrl ??
                  title.titleUrl ??
                  'https://${title.host}/',
              title: title.name,
              source: SuggestionSource.library,
            ),
        ];
  switch (filter) {
    case SearchFilter.all:
      if (trimmed.isEmpty) return const [];
      final seen = <String>{};
      return [
        for (final suggestion in [
          ...await fromBookmarks(),
          ...await fromLibrary(),
        ])
          if (seen.add(suggestion.url)) suggestion,
      ];
    case SearchFilter.bookmarks:
      return fromBookmarks();
    case SearchFilter.library:
      return fromLibrary();
  }
}

/// Full-screen search with filter tabs, opened by tapping the address pill.
/// Pops with the text to load, or null when cancelled.
class AddressScreen extends ConsumerStatefulWidget {
  const AddressScreen({required this.initialText, super.key});

  final String initialText;

  @override
  ConsumerState<AddressScreen> createState() => _AddressScreenState();
}

class _AddressScreenState extends ConsumerState<AddressScreen>
    with SingleTickerProviderStateMixin {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialText)
        ..selection = TextSelection(
          baseOffset: 0,
          extentOffset: widget.initialText.length,
        );
  final FocusNode _focus = FocusNode();
  late final TabController _tabs = TabController(
    length: SearchFilter.values.length,
    vsync: this,
  );
  Map<SearchFilter, List<AddressSuggestion>> _suggestions = const {};
  String? _clipboardUrl;
  int _queryGeneration = 0;

  /// The field starts with the current page's URL; that text is not a
  /// search until the user edits it.
  bool _edited = false;

  String get _query => _edited ? _controller.text : '';

  @override
  void initState() {
    super.initState();
    unawaited(_readClipboard());
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _readClipboard() async {
    // Browsers ask for permission to read the clipboard; the web build
    // does not offer the copied link rather than prompt on every search.
    if (kIsWeb) return;
    final ClipboardData? data;
    try {
      data = await Clipboard.getData(Clipboard.kTextPlain);
    } on PlatformException {
      return;
    }
    final text = data?.text?.trim() ?? '';
    if (!mounted || !isRecordableUrl(text) || text == widget.initialText) {
      return;
    }
    setState(() => _clipboardUrl = text);
  }

  /// Loads every tab's rows, so swiping between tabs shows them at once.
  Future<void> _refresh() async {
    final generation = ++_queryGeneration;
    final bookmarks = ref.read(bookmarkRepositoryProvider);
    const filters = SearchFilter.values;
    final library = ref.read(libraryRepositoryProvider);
    final lists = await Future.wait([
      for (final filter in filters)
        loadAddressSuggestions(
          bookmarks,
          _query,
          filter: filter,
          library: library,
        ),
    ]);
    final results = {
      for (var i = 0; i < filters.length; i++) filters[i]: lists[i],
    };
    if (mounted && generation == _queryGeneration) {
      setState(() => _suggestions = results);
    }
  }

  void _submit(String text) {
    if (text.trim().isEmpty) return;
    Navigator.pop(context, text);
  }

  /// The arrow on a row: puts its address in the field to edit.
  void _fill(String url) {
    _controller.value = TextEditingValue(
      text: url,
      selection: TextSelection.collapsed(offset: url.length),
    );
    _edited = true;
    _focus.requestFocus();
    unawaited(_refresh());
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim();
    final clipboardUrl = _clipboardUrl;
    final icons = ref.watch(siteIconsProvider).value ?? const {};

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          focusNode: _focus,
          autofocus: true,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.go,
          autocorrect: false,
          decoration: const InputDecoration(
            hintText: 'Search or type a web address',
            border: InputBorder.none,
          ),
          onChanged: (_) {
            setState(() => _edited = true);
            unawaited(_refresh());
          },
          onSubmitted: _submit,
        ),
        actions: [
          if (_controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Clear',
              icon: const Icon(Icons.close_rounded),
              onPressed: () {
                _controller.clear();
                setState(() => _edited = true);
                unawaited(_refresh());
              },
            ),
        ],
        bottom: TabBar(
          controller: _tabs,
          dividerColor: Colors.transparent,
          indicatorSize: TabBarIndicatorSize.label,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
          tabs: [
            for (final filter in SearchFilter.values) Tab(text: filter.label),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          for (final filter in SearchFilter.values)
            _buildList(
              context,
              filter,
              _suggestions[filter] ?? const [],
              query,
              clipboardUrl,
              icons,
            ),
        ],
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    SearchFilter filter,
    List<AddressSuggestion> suggestions,
    String query,
    String? clipboardUrl,
    Map<String, Uint8List> icons,
  ) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.only(bottom: Spacing.xl),
      children: [
        if (filter == SearchFilter.all && clipboardUrl != null && query.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.lg,
              Spacing.sm,
              Spacing.lg,
              0,
            ),
            child: ActionChip(
              avatar: const Icon(Icons.content_paste_rounded, size: 18),
              label: Text('Open copied link: ${displayHost(clipboardUrl)}'),
              onPressed: () => _submit(clipboardUrl),
            ),
          ),
        if (filter == SearchFilter.all && query.isNotEmpty)
          ListTile(
            leading: const _LeadingIcon(Icons.search_rounded),
            title: Text(query, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              resolveAddressInput(query).startsWith(defaultSearchUrl)
                  ? 'Search the web'
                  : 'Open address',
            ),
            trailing: _FillButton(onPressed: () => _fill(query)),
            onTap: () => _submit(query),
          ),
        if (filter == SearchFilter.all &&
            query.isEmpty &&
            suggestions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.xl,
              Spacing.lg,
              Spacing.xl,
              Spacing.xs,
            ),
            child: Text(
              'Recent',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        for (final suggestion in suggestions)
          _SuggestionTile(
            suggestion: suggestion,
            icon: icons[_iconHost(suggestion.url)],
            onTap: () => _submit(suggestion.url),
            onFill: () => _fill(suggestion.url),
          ),
        if (suggestions.isEmpty && filter != SearchFilter.all)
          Padding(
            padding: const EdgeInsets.only(top: Spacing.xxxl),
            child: EmptyState(
              icon: switch (filter) {
                SearchFilter.library => Icons.collections_bookmark_outlined,
                _ => Icons.bookmark_outline_rounded,
              },
              title: query.isEmpty ? 'Nothing here yet' : 'No matches',
              message: query.isEmpty
                  ? 'Pages and comics you save show up here.'
                  : 'Try another word, or switch to All to search the web.',
            ),
          ),
      ],
    );
  }
}

String _iconHost(String url) {
  final host = Uri.tryParse(url)?.host ?? '';
  return host.startsWith('www.') ? host.substring(4) : host;
}

class _SuggestionTile extends StatelessWidget {
  const _SuggestionTile({
    required this.suggestion,
    required this.icon,
    required this.onTap,
    required this.onFill,
  });

  final AddressSuggestion suggestion;
  final Uint8List? icon;
  final VoidCallback onTap;
  final VoidCallback onFill;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final host = displayHost(suggestion.url);
    final title = suggestion.title.isEmpty ? host : suggestion.title;
    return ListTile(
      leading: Stack(
        clipBehavior: Clip.none,
        children: [
          SiteIcon(host: host, png: icon, size: Sizes.avatar),
          if (suggestion.isBookmark)
            Positioned(
              right: -4,
              bottom: -4,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: theme.colorScheme.surface,
                    width: 1.5,
                  ),
                ),
                child: Icon(
                  Icons.bookmark_rounded,
                  size: 12,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
            ),
        ],
      ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        host,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
      ),
      trailing: _FillButton(onPressed: onFill),
      onTap: onTap,
    );
  }
}

class _LeadingIcon extends StatelessWidget {
  const _LeadingIcon(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: Sizes.avatar,
      height: Sizes.avatar,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 20, color: colors.onSurfaceVariant),
    );
  }
}

class _FillButton extends StatelessWidget {
  const _FillButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Edit this address',
      onPressed: onPressed,
      icon: const Icon(Icons.north_west_rounded, size: 20),
    );
  }
}
