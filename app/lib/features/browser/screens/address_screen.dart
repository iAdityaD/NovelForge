import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/url/address_input.dart';
import '../../../data/repositories/bookmark_repository.dart';
import '../../../data/repositories/history_repository.dart';
import '../../../ui/theme/tokens.dart';

/// A suggestion row in the address screen.
class AddressSuggestion {
  const AddressSuggestion({
    required this.url,
    required this.title,
    required this.isBookmark,
  });

  final String url;
  final String title;
  final bool isBookmark;
}

/// Bookmarks first, then history, without duplicate URLs.
Future<List<AddressSuggestion>> loadAddressSuggestions(
  BookmarkRepository bookmarks,
  HistoryRepository history,
  String query,
) async {
  if (query.trim().isEmpty) return const [];
  final bookmarkMatches = bookmarks.search(query);
  final historyMatches = history.search(query);
  final seen = <String>{};
  return [
    for (final bookmark in await bookmarkMatches)
      if (seen.add(bookmark.url))
        AddressSuggestion(
          url: bookmark.url,
          title: bookmark.title,
          isBookmark: true,
        ),
    for (final entry in await historyMatches)
      if (seen.add(entry.url))
        AddressSuggestion(
          url: entry.url,
          title: entry.title,
          isBookmark: false,
        ),
  ];
}

/// Full-screen search and suggestions, opened by tapping the address field.
/// Pops with the text to load, or null when cancelled.
class AddressScreen extends ConsumerStatefulWidget {
  const AddressScreen({required this.initialText, super.key});

  final String initialText;

  @override
  ConsumerState<AddressScreen> createState() => _AddressScreenState();
}

class _AddressScreenState extends ConsumerState<AddressScreen> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialText)
        ..selection = TextSelection(
          baseOffset: 0,
          extentOffset: widget.initialText.length,
        );
  List<AddressSuggestion> _suggestions = const [];
  String? _clipboardUrl;
  int _queryGeneration = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_readClipboard());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _readClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted || !isRecordableUrl(text) || text == widget.initialText) {
      return;
    }
    setState(() => _clipboardUrl = text);
  }

  Future<void> _onChanged(String query) async {
    final generation = ++_queryGeneration;
    final suggestions = await loadAddressSuggestions(
      ref.read(bookmarkRepositoryProvider),
      ref.read(historyRepositoryProvider),
      query,
    );
    if (mounted && generation == _queryGeneration) {
      setState(() => _suggestions = suggestions);
    }
  }

  void _submit(String text) {
    if (text.trim().isEmpty) return;
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _controller.text.trim();
    final clipboardUrl = _clipboardUrl;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          autofocus: true,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.go,
          autocorrect: false,
          decoration: const InputDecoration(
            hintText: 'Search or type a web address',
            border: InputBorder.none,
          ),
          onChanged: (value) {
            setState(() {});
            unawaited(_onChanged(value));
          },
          onSubmitted: _submit,
        ),
        actions: [
          if (_controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Clear',
              icon: const Icon(Icons.close),
              onPressed: () {
                _controller.clear();
                setState(() => _suggestions = const []);
              },
            ),
        ],
      ),
      body: ListView(
        children: [
          if (clipboardUrl != null && query.isEmpty)
            Padding(
              padding: const EdgeInsets.all(Spacing.md),
              child: ActionChip(
                avatar: const Icon(Icons.content_paste, size: 18),
                label: Text('Open copied link: ${displayHost(clipboardUrl)}'),
                onPressed: () => _submit(clipboardUrl),
              ),
            ),
          if (query.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.search),
              title: Text(query, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                resolveAddressInput(query).startsWith(defaultSearchUrl)
                    ? 'Search the web'
                    : 'Open address',
              ),
              onTap: () => _submit(query),
            ),
          for (final suggestion in _suggestions)
            ListTile(
              leading: Icon(
                suggestion.isBookmark ? Icons.bookmark_outline : Icons.history,
              ),
              title: Text(
                suggestion.title.isEmpty
                    ? displayHost(suggestion.url)
                    : suggestion.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                suggestion.url,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
              onTap: () => _submit(suggestion.url),
            ),
        ],
      ),
    );
  }
}
