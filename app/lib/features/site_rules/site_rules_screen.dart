import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/relative_time.dart';
import '../../data/db/app_database.dart';
import '../../data/repositories/site_rule_repository.dart';
import '../../ui/components/empty_state.dart';
import '../../ui/components/grouped_card.dart';
import '../../ui/components/site_avatar.dart';
import '../../ui/components/site_row.dart';
import '../../ui/components/undo_snack_bar.dart';
import '../../ui/theme/tokens.dart';

/// Rules saved with "Fix this page" (UI_UX.md, Settings → Site rules): one
/// per site, with what it fixes and whether it still matches. Swipe or
/// tap ✕ to delete, with Undo.
class SiteRulesScreen extends ConsumerWidget {
  const SiteRulesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(siteRulesProvider).value ?? const [];
    return Scaffold(
      appBar: AppBar(title: const Text('Site rules')),
      body: rules.isEmpty
          ? const EmptyState(
              icon: Icons.rule_rounded,
              title: 'No site rules yet',
              message:
                  'When the reader misses pages or the next chapter on a '
                  'site, open the page menu and tap "Fix this page". The '
                  'rule you make shows up here.',
            )
          : ListView(
              padding: const EdgeInsets.only(
                top: Spacing.sm,
                bottom: Spacing.xxl,
              ),
              children: [
                GroupedCard(
                  children: [for (final rule in rules) _RuleRow(rule: rule)],
                ),
              ],
            ),
    );
  }
}

class _RuleRow extends ConsumerWidget {
  const _RuleRow({required this.rule});

  final SiteRuleRow rule;

  static String describe(SiteRuleRow rule) => [
    if (rule.content != null) 'Pages',
    if (rule.next != null) 'Next',
    if (rule.prev != null) 'Previous',
  ].join(' · ');

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final repository = ref.read(siteRuleRepositoryProvider);
    final removed = await repository.delete(rule.host);
    if (removed == null || !context.mounted) return;
    showUndoSnackBar(
      context,
      message: 'Rule for ${rule.host} deleted',
      onUndo: () => unawaited(repository.restore(removed)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final updated = relativeTime(rule.updatedAt, DateTime.now());
    return Dismissible(
      key: ValueKey(rule.host),
      direction: DismissDirection.endToStart,
      background: const DeleteSwipeBackground(),
      onDismissed: (_) => unawaited(_delete(context, ref)),
      child: ListTile(
        contentPadding: const EdgeInsetsDirectional.only(
          start: Spacing.xl,
          end: Spacing.sm,
        ),
        leading: SiteAvatar(host: rule.host),
        title: Text(rule.host, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '${describe(rule)} · $updated'),
              if (rule.stale)
                TextSpan(
                  text: '\nNo longer matches. Fix the page again.',
                  style: TextStyle(color: colors.error),
                ),
            ],
          ),
        ),
        isThreeLine: rule.stale,
        trailing: IconButton(
          tooltip: 'Delete rule for ${rule.host}',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => unawaited(_delete(context, ref)),
        ),
      ),
    );
  }
}
