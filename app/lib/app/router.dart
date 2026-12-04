import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../core/navigation/reader_request.dart';
import '../core/navigation/routes.dart';
import '../features/bookmarks/bookmarks_screen.dart';
import '../features/browser/browser_screen.dart';
import '../features/developer/developer_screen.dart';
import '../features/history/history_screen.dart';
import '../features/reader/reader_screen.dart';
import '../features/settings/ad_blocker_screen.dart';
import '../features/settings/browser_settings_screen.dart';
import '../features/settings/redirects_screen.dart';
import '../features/site_rules/site_rules_screen.dart';

part 'router.g.dart';

/// The browser is the root screen; the home menu pushes the other screens
/// on top of it (DECISIONS.md D15).
@Riverpod(keepAlive: true)
GoRouter appRouter(Ref ref) {
  final router = GoRouter(
    initialLocation: AppRoutes.browse,
    routes: [
      GoRoute(
        path: AppRoutes.browse,
        builder: (context, state) => const BrowserScreen(),
      ),
      GoRoute(
        path: AppRoutes.history,
        builder: (context, state) => const HistoryScreen(),
      ),
      GoRoute(
        path: AppRoutes.bookmarks,
        builder: (context, state) => const BookmarksScreen(),
      ),
      GoRoute(
        path: AppRoutes.developer,
        builder: (context, state) => const DeveloperScreen(),
      ),
      GoRoute(
        path: AppRoutes.adBlocker,
        builder: (context, state) => const AdBlockerScreen(),
      ),
      GoRoute(
        path: AppRoutes.redirects,
        builder: (context, state) => const RedirectsScreen(),
      ),
      GoRoute(
        path: AppRoutes.browserSettings,
        builder: (context, state) => const BrowserSettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.siteRules,
        builder: (context, state) => const SiteRulesScreen(),
      ),
      GoRoute(
        path: AppRoutes.reader,
        builder: (context, state) =>
            ReaderScreen(request: state.extra! as ReaderRequest),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
}
