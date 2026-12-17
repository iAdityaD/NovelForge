import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../core/navigation/reader_request.dart';
import '../core/navigation/routes.dart';
import '../features/bookmarks/bookmarks_screen.dart';
import '../features/browser/browser_screen.dart';
import '../features/developer/developer_screen.dart';
import '../features/history/history_screen.dart';
import '../features/library/library_screen.dart';
import '../features/library/migrate_screen.dart';
import '../features/library/title_screen.dart';
import '../features/more/more_screen.dart';
import '../features/reader/reader_screen.dart';
import '../features/reader/text_reader_screen.dart';
import '../features/settings/about_screen.dart';
import '../features/settings/ad_blocker_screen.dart';
import '../features/settings/appearance_screen.dart';
import '../features/settings/browser_settings_screen.dart';
import '../features/settings/redirects_screen.dart';
import '../features/settings/update_settings_screen.dart';
import '../features/site_rules/site_rules_screen.dart';
import '../features/updates/updates_screen.dart';
import 'app_shell.dart';

part 'router.g.dart';

final _rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// Five destinations in the app shell, each with its own back stack
/// (DECISIONS.md D32). Settings, the reader and other deeper screens open
/// above the shell on the root navigator.
@Riverpod(keepAlive: true)
GoRouter appRouter(Ref ref) {
  GoRoute above(String path, Widget Function(GoRouterState) build) => GoRoute(
    path: path,
    parentNavigatorKey: _rootKey,
    builder: (context, state) => build(state),
  );

  final router = GoRouter(
    navigatorKey: _rootKey,
    initialLocation: AppRoutes.library,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.library,
                builder: (context, state) => const LibraryScreen(),
                routes: [
                  GoRoute(
                    path: 'title/:id',
                    builder: (context, state) => TitleScreen(
                      titleId: int.parse(state.pathParameters['id']!),
                    ),
                    routes: [
                      GoRoute(
                        path: 'migrate',
                        builder: (context, state) => MigrateScreen(
                          titleId: int.parse(state.pathParameters['id']!),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.updates,
                builder: (context, state) => const UpdatesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.browse,
                builder: (context, state) => const BrowserScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.history,
                builder: (context, state) => const HistoryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.more,
                builder: (context, state) => const MoreScreen(),
              ),
            ],
          ),
        ],
      ),
      above(AppRoutes.bookmarks, (_) => const BookmarksScreen()),
      above(AppRoutes.developer, (_) => const DeveloperScreen()),
      above(AppRoutes.adBlocker, (_) => const AdBlockerScreen()),
      above(AppRoutes.redirects, (_) => const RedirectsScreen()),
      above(AppRoutes.browserSettings, (_) => const BrowserSettingsScreen()),
      above(AppRoutes.siteRules, (_) => const SiteRulesScreen()),
      above(AppRoutes.appearance, (_) => const AppearanceScreen()),
      above(AppRoutes.updateSettings, (_) => const UpdateSettingsScreen()),
      above(AppRoutes.about, (_) => const AboutScreen()),
      above(
        AppRoutes.textReader,
        (state) => TextReaderScreen(request: state.extra! as ReaderRequest),
      ),
      above(
        AppRoutes.reader,
        (state) => ReaderScreen(request: state.extra! as ReaderRequest),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
}
