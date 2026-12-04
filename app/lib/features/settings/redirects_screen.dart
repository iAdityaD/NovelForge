import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/db/app_database.dart';
import '../../data/repositories/ad_block_repository.dart';
import '../../ui/components/empty_state.dart';
import '../../ui/components/grouped_card.dart';
import '../../ui/components/section_header.dart';
import '../../ui/components/tinted_icon.dart';
import '../../ui/theme/tokens.dart';

/// The site → site pairs the user allowed or blocked from the "Blocked a
/// redirect" message.
class RedirectsScreen extends ConsumerWidget {
  const RedirectsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(redirectRulesProvider).value ?? const [];
    final allowed = rules.where((rule) => rule.allow).toList();
    final blocked = rules.where((rule) => !rule.allow).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Redirects')),
      body: rules.isEmpty
          ? const EmptyState(
              icon: Icons.alt_route_rounded,
              title: 'No choices yet',
              message:
                  'When a page tries to take you to another site, tap Allow '
                  'or Block and it shows up here.',
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: Spacing.xxl),
              children: [
                if (allowed.isNotEmpty) ...[
                  const SectionHeader('Allowed'),
                  GroupedCard(
                    children: [
                      for (final rule in allowed) _RuleRow(rule: rule),
                    ],
                  ),
                ],
                if (blocked.isNotEmpty) ...[
                  const SectionHeader('Blocked'),
                  GroupedCard(
                    children: [
                      for (final rule in blocked) _RuleRow(rule: rule),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}

enum _RuleAction { allow, block, remove }

class _RuleRow extends ConsumerWidget {
  const _RuleRow({required this.rule});

  final RedirectRule rule;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.read(adBlockRepositoryProvider);
    return ListTile(
      leading: TintedIcon(
        rule.allow ? Icons.check_rounded : Icons.block_rounded,
        tint: rule.allow ? IconTint.tertiary : IconTint.secondary,
      ),
      title: Text(rule.toHost),
      subtitle: Text('From ${rule.fromHost}'),
      trailing: PopupMenuButton<_RuleAction>(
        tooltip: 'Change',
        onSelected: (action) => unawaited(switch (action) {
          _RuleAction.allow => repository.setRedirectRule(
            rule.fromHost,
            rule.toHost,
            allow: true,
          ),
          _RuleAction.block => repository.setRedirectRule(
            rule.fromHost,
            rule.toHost,
            allow: false,
          ),
          _RuleAction.remove => repository.removeRedirectRule(
            rule.fromHost,
            rule.toHost,
          ),
        }),
        itemBuilder: (context) => [
          if (rule.allow)
            const PopupMenuItem(value: _RuleAction.block, child: Text('Block'))
          else
            const PopupMenuItem(value: _RuleAction.allow, child: Text('Allow')),
          const PopupMenuItem(value: _RuleAction.remove, child: Text('Forget')),
        ],
      ),
    );
  }
}
