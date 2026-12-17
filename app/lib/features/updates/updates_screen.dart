import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/relative_time.dart';
import '../../core/navigation/open_url_request.dart';
import '../../core/navigation/routes.dart';
import '../../data/db/app_database.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/repositories/update_settings_repository.dart';
import '../../engine_host/library_update_checker.dart';
import '../../ui/components/empty_state.dart';
import '../../ui/components/section_header.dart';
import '../../ui/components/site_avatar.dart';
import '../../ui/components/title_cover.dart';
import '../../ui/theme/tokens.dart';

/// Updates: new chapters of the series the user tracks, newest first and
/// grouped by day (UI_UX.md, Updates). A chapter is new when a later look
/// at its series page lists it.
class UpdatesScreen extends ConsumerWidget {
  const UpdatesScreen({super.key});

  void _open(
    BuildContext context,
    WidgetRef ref,
    String url, {
    bool openReader = false,
  }) {
    ref
        .read(openUrlRequestsProvider.notifier)
        .post(OpenUrlRequest(url, openReader: openReader));
    context.go(AppRoutes.browse);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final updates = ref.watch(libraryUpdatesProvider).value;
    final titles = ref.watch(libraryAllProvider).value ?? const [];
    final tracked = titles.where((title) => title.trackUpdates).toList();
    final unread = updates?.where((update) => update.isUnread).length ?? 0;
    final now = DateTime.now();
    final check = ref.watch(updateCheckProvider);
    final checker = ref.read(updateCheckProvider.notifier);
    final lastCheck = ref.watch(updateSettingsProvider).value?.lastCheck;
    // The app reads series pages itself; the web build sends the user to
    // them (D32).
    final VoidCallback? onCheck = tracked.isEmpty
        ? null
        : checker.available
        ? () => unawaited(checker.run())
        : () => _showCheckSheet(context, ref, tracked);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Updates'),
        actions: [
          IconButton(
            tooltip: 'Check for new chapters',
            onPressed: check is UpdateCheckRunning ? null : onCheck,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'Update settings',
            onPressed: () => context.push(AppRoutes.updateSettings),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: updates == null
          ? const SizedBox.shrink()
          : CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: _Summary(
                    tracked: tracked.length,
                    unread: unread,
                    check: check,
                    lastCheck: lastCheck,
                    onCheck: onCheck,
                    onCancel: checker.cancel,
                  ),
                ),
                if (updates.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyState(
                      icon: Icons.new_releases_outlined,
                      title: 'No new chapters yet',
                      message: tracked.isEmpty
                          ? 'Add series to your library and they are '
                                'tracked for new chapters.'
                          : 'When a series you track lists a new chapter, '
                                'it shows up here.',
                      actionLabel: tracked.isEmpty ? 'Browse sites' : null,
                      onAction: tracked.isEmpty
                          ? () => context.go(AppRoutes.browse)
                          : null,
                    ),
                  )
                else
                  for (final (day, group) in groupUpdatesByDay(updates, now))
                    SliverMainAxisGroup(
                      slivers: [
                        SliverToBoxAdapter(child: SectionHeader(day)),
                        SliverList.builder(
                          itemCount: group.length,
                          itemBuilder: (context, index) => _UpdateRow(
                            update: group[index],
                            now: now,
                            onTap: () => _open(
                              context,
                              ref,
                              group[index].chapter.url,
                              openReader: true,
                            ),
                            onTitleTap: () => context.go(
                              AppRoutes.title(group[index].title.id),
                            ),
                          ),
                        ),
                      ],
                    ),
                const SliverToBoxAdapter(child: SizedBox(height: Spacing.xxl)),
              ],
            ),
    );
  }

  Future<void> _showCheckSheet(
    BuildContext context,
    WidgetRef ref,
    List<LibraryTitle> tracked,
  ) => showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.92,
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
              'Check for new chapters',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
            child: Text(
              'Opening a series page reads its whole chapter list and adds '
              'what is new to Updates. Automatic checks in the background '
              'come with the Android app.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SectionHeader('Tracked series'),
          for (final title in tracked)
            ListTile(
              leading: SiteAvatar(host: title.host),
              title: Text(
                title.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                'Looked ${relativeTime(title.updatedAt, DateTime.now())}',
              ),
              trailing: const Icon(Icons.refresh_rounded),
              enabled: title.titleUrl != null,
              onTap: () {
                Navigator.pop(sheetContext);
                _open(context, ref, title.titleUrl!);
              },
            ),
        ],
      ),
    ),
  );
}

/// [updates] (newest first) in day groups: Today, Yesterday, then dates.
List<(String, List<LibraryUpdate>)> groupUpdatesByDay(
  List<LibraryUpdate> updates,
  DateTime now,
) {
  final today = DateTime(now.year, now.month, now.day);
  String label(DateTime time) {
    final day = DateTime(time.year, time.month, time.day);
    final days = today.difference(day).inDays;
    if (days <= 0) return 'Today';
    if (days == 1) return 'Yesterday';
    if (days < 7) return '$days days ago';
    return '${day.day}/${day.month}/${day.year}';
  }

  final groups = <(String, List<LibraryUpdate>)>[];
  for (final update in updates) {
    final name = label(update.chapter.foundAt ?? now);
    if (groups.isEmpty || groups.last.$1 != name) {
      groups.add((name, [update]));
    } else {
      groups.last.$2.add(update);
    }
  }
  return groups;
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.tracked,
    required this.unread,
    required this.check,
    required this.lastCheck,
    required this.onCheck,
    required this.onCancel,
  });

  final int tracked;
  final int unread;
  final UpdateCheckState check;
  final DateTime? lastCheck;
  final VoidCallback? onCheck;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final now = DateTime.now();
    final check = this.check;
    final lastCheck = this.lastCheck;
    final String headline;
    final String detail;
    switch (check) {
      case UpdateCheckRunning(:final done, :final total, :final current):
        headline = 'Checking ${done + 1} of $total';
        detail = current;
      case UpdateCheckFinished(:final result):
        headline = result.newChapters == 0
            ? (unread == 0 ? 'You are caught up' : '$unread new chapters')
            : 'Found ${result.newChapters} new '
                  '${result.newChapters == 1 ? 'chapter' : 'chapters'}';
        detail = [
          if (result.cancelled) 'Stopped' else 'Checked just now',
          if (result.failed.isNotEmpty)
            '${result.failed.length} could not be read',
        ].join(' · ');
      case UpdateCheckIdle():
        headline = unread == 0
            ? 'You are caught up'
            : '$unread new ${unread == 1 ? 'chapter' : 'chapters'}';
        detail = [
          'Tracking $tracked series',
          if (lastCheck != null) 'checked ${relativeTime(lastCheck, now)}',
        ].join(' · ');
    }
    final running = check is UpdateCheckRunning;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Spacing.lg, Spacing.sm, Spacing.lg, 0),
      child: Material(
        color: colors.primaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(Radii.card + 4),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(Spacing.lg),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          headline,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(height: Spacing.xxs),
                        Text(
                          detail,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                  if (running)
                    TextButton(onPressed: onCancel, child: const Text('Stop'))
                  else
                    FilledButton.tonalIcon(
                      onPressed: onCheck,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Check now'),
                    ),
                ],
              ),
            ),
            if (check case UpdateCheckRunning(:final done, :final total))
              LinearProgressIndicator(
                value: total == 0 ? null : done / total,
                minHeight: 3,
              ),
          ],
        ),
      ),
    );
  }
}

class _UpdateRow extends StatelessWidget {
  const _UpdateRow({
    required this.update,
    required this.now,
    required this.onTap,
    required this.onTitleTap,
  });

  final LibraryUpdate update;
  final DateTime now;
  final VoidCallback onTap;
  final VoidCallback onTitleTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final unread = update.isUnread;
    final found = update.chapter.foundAt;
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.only(
        left: Spacing.lg,
        right: Spacing.xs,
      ),
      leading: Semantics(
        button: true,
        label: 'Open ${update.title.name}',
        child: InkWell(
          onTap: onTitleTap,
          borderRadius: BorderRadius.circular(Radii.sm),
          child: SizedBox(
            width: 40,
            height: 56,
            child: TitleCover(title: update.title, width: 40),
          ),
        ),
      ),
      title: Text(
        update.title.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleSmall?.copyWith(
          color: unread ? null : colors.onSurfaceVariant,
        ),
      ),
      subtitle: Text(
        [
          update.chapter.label,
          if (found != null) relativeTime(found, now),
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: unread ? colors.primary : colors.onSurfaceVariant,
          fontWeight: unread ? FontWeight.w600 : null,
        ),
      ),
      trailing: IconButton(
        tooltip: 'Read ${update.chapter.label}',
        onPressed: onTap,
        icon: Icon(
          unread ? Icons.play_circle_fill_rounded : Icons.check_circle_outline,
          color: unread ? colors.primary : colors.outline,
        ),
      ),
    );
  }
}
