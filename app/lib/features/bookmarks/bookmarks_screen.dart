import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/navigation/open_url_request.dart';
import '../../core/navigation/routes.dart';
import '../../core/url/address_input.dart';
import '../../data/db/app_database.dart';
import '../../data/repositories/bookmark_repository.dart';
import '../../ui/components/empty_state.dart';
import '../../ui/components/undo_snack_bar.dart';
import '../../ui/theme/tokens.dart';

// Written by hand: riverpod_generator cannot resolve Drift's generated row
// types in the same build step (DECISIONS.md D10).
final allBookmarksProvider = StreamProvider.autoDispose<List<Bookmark>>(
  (ref) => ref.watch(bookmarkRepositoryProvider).watchAll(),
);

/// Simple bookmark list. Add bookmarks from the browser's page sheet.
class BookmarksScreen extends ConsumerWidget {
  const BookmarksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookmarks = ref.watch(allBookmarksProvider);
    final list = bookmarks.value ?? const <Bookmark>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Bookmarks')),
      body: bookmarks.isLoading && list.isEmpty
          ? const SizedBox.shrink()
          : list.isEmpty
          ? EmptyState(
              icon: Icons.bookmark_outline,
              title: 'No bookmarks yet',
              message: 'Use Bookmark in a page\'s options to save it here.',
              actionLabel: 'Start browsing',
              onAction: () => context.go(AppRoutes.browse),
            )
          : ListView.builder(
              itemCount: list.length,
              itemBuilder: (context, index) {
                final bookmark = list[index];
                return Dismissible(
                  key: ValueKey(bookmark.id),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    color: Theme.of(context).colorScheme.errorContainer,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: Spacing.xl),
                    child: const Icon(Icons.delete_outline),
                  ),
                  onDismissed: (_) => _remove(context, ref, bookmark),
                  child: ListTile(
                    leading: const Icon(Icons.bookmark_outline),
                    title: Text(
                      bookmark.title.isEmpty
                          ? displayHost(bookmark.url)
                          : bookmark.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      displayHost(bookmark.url),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () {
                      ref
                          .read(openUrlRequestsProvider.notifier)
                          .post(OpenUrlRequest(bookmark.url));
                      context.go(AppRoutes.browse);
                    },
                  ),
                );
              },
            ),
    );
  }

  void _remove(BuildContext context, WidgetRef ref, Bookmark bookmark) {
    final repository = ref.read(bookmarkRepositoryProvider);
    unawaited(repository.remove(bookmark.url));
    showUndoSnackBar(
      context,
      message: 'Bookmark removed',
      onUndo: () => unawaited(repository.restore(bookmark)),
    );
  }
}
