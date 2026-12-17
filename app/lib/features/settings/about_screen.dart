import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../ui/components/brand_mark.dart';
import '../../ui/components/grouped_card.dart';
import '../../ui/components/section_header.dart';
import '../../ui/theme/tokens.dart';

/// More → About: version, privacy, and what the web version can do.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Spacing.xxl),
        children: [
          const SizedBox(height: Spacing.xl),
          const Center(child: BrandMark(size: 72)),
          const SizedBox(height: Spacing.md),
          const Center(child: Wordmark()),
          const SizedBox(height: Spacing.xs),
          Center(
            child: Text(
              kIsWeb ? 'Version 0.2 · web preview' : 'Version 0.2',
              style: theme.textTheme.bodySmall,
            ),
          ),
          const SectionHeader('Privacy'),
          const GroupedCard(
            children: [
              ListTile(
                leading: Icon(Icons.lock_outline_rounded),
                title: Text('Everything stays on this device'),
                subtitle: Text(
                  'No account, no analytics. NovelForge only loads the '
                  'pages you open and the filter lists you keep.',
                ),
              ),
            ],
          ),
          if (kIsWeb) ...[
            const SectionHeader('On the web'),
            const GroupedCard(
              children: [
                ListTile(
                  leading: Icon(Icons.check_circle_outline_rounded),
                  title: Text('Works here'),
                  subtitle: Text(
                    'Library, Updates, History, settings, and sites that '
                    'allow being shown inside another page.',
                  ),
                ),
                ListTile(
                  leading: Icon(Icons.phone_android_rounded),
                  title: Text('Needs the Android app'),
                  subtitle: Text(
                    'The ad-blocker, reader mode, fetching chapter lists '
                    'and most sites. Browsers stop one site from reading '
                    'or blocking another, so these need the app\'s own '
                    'browser.',
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
