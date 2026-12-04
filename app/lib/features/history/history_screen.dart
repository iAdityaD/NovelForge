import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/navigation/open_url_request.dart';
import '../../core/navigation/routes.dart';
import '../../core/url/address_input.dart';
import '../../data/db/app_database.dart';
import '../../data/repositories/history_repository.dart';
import '../../ui/components/empty_state.dart';
import '../../ui/components/section_header.dart';
import '../../ui/components/undo_snack_bar.dart';
import '../../ui/theme/tokens.dart';
import 'history_grouping.dart';

// Written by hand: riverpod_generator cannot resolve Drift's generated row
// types in the same build step (DECISIONS.md D10).
final browsingHistoryProvider = StreamProvider.autoDispose
    .family<List<HistoryEntry>, String>(
      (ref, query) => ref.watch(historyRepositoryProvider).watch(query: query),
    );

/// History with Reading and Browsing tabs (UI_UX.md, History).
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: 1,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('History'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Reading'),
              Tab(text: 'Browsing'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            EmptyState(
              icon: Icons.auto_stories_outlined,
              title: 'No chapters yet',
              message: 'Chapters you open in the reader will show up here.',
            ),
            _BrowsingHistory(),
          ],
        ),
      ),
    );
  }
}

class _BrowsingHistory extends ConsumerStatefulWidget {
  const _BrowsingHistory();

  @override
  ConsumerState<_BrowsingHistory> createState() => _BrowsingHistoryState();
}

class _BrowsingHistoryState extends ConsumerState<_BrowsingHistory> {
  String _query = '';

  HistoryRepository get _repository => ref.read(historyRepositoryProvider);

  void _open(HistoryEntry entry) {
    ref.read(openUrlRequestsProvider.notifier).post(OpenUrlRequest(entry.url));
    context.go(AppRoutes.browse);
  }

  void _delete(HistoryEntry entry) {
    unawaited(_repository.delete(entry.id));
    showUndoSnackBar(
      context,
      message: 'Removed from history',
      onUndo: () => unawaited(_repository.restore([entry])),
    );
  }

  Future<void> _clearAll() async {
    final removed = await _repository.clear();
    if (!mounted || removed.isEmpty) return;
    showUndoSnackBar(
      context,
      message: 'Browsing history cleared',
      onUndo: () => unawaited(_repository.restore(removed)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(browsingHistoryProvider(_query));
    final entries = history.value ?? const <HistoryEntry>[];
    final groups = groupHistoryByDay(entries, now: DateTime.now());

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.lg,
            Spacing.md,
            Spacing.sm,
            Spacing.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: SearchBar(
                  hintText: 'Search history',
                  leading: const Icon(Icons.search),
                  elevation: const WidgetStatePropertyAll(0),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              PopupMenuButton<void>(
                tooltip: 'More',
                itemBuilder: (context) => [
                  PopupMenuItem(
                    enabled: entries.isNotEmpty,
                    onTap: _clearAll,
                    child: const Text('Clear browsing history'),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: history.isLoading && entries.isEmpty
              ? const SizedBox.shrink()
              : entries.isEmpty
              ? EmptyState(
                  icon: Icons.history,
                  title: _query.isEmpty ? 'Nothing here yet' : 'No matches',
                  message: _query.isEmpty
                      ? 'Pages you visit will show up here. Private tabs are never saved.'
                      : 'Try a different word or site name.',
                  actionLabel: _query.isEmpty ? 'Start browsing' : null,
                  onAction: _query.isEmpty
                      ? () => context.go(AppRoutes.browse)
                      : null,
                )
              : ListView(
                  children: [
                    for (final group in groups) ...[
                      SectionHeader(group.label),
                      for (final entry in group.entries)
                        Dismissible(
                          key: ValueKey(entry.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            color: Theme.of(context).colorScheme.errorContainer,
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: Spacing.xl),
                            child: const Icon(Icons.delete_outline),
                          ),
                          onDismissed: (_) => _delete(entry),
                          child: ListTile(
                            leading: const Icon(Icons.public),
                            title: Text(
                              entry.title.isEmpty
                                  ? displayHost(entry.url)
                                  : entry.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              displayHost(entry.url),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () => _open(entry),
                          ),
                        ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}
