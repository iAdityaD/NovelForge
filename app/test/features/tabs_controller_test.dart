import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/data/db/app_database.dart';
import 'package:novelforge/data/repositories/history_repository.dart';
import 'package:novelforge/data/repositories/tab_session_repository.dart';
import 'package:novelforge/features/browser/state/tabs_controller.dart';

import '../helpers.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;

  TabsController tabs() => container.read(tabsControllerProvider.notifier);
  List<String> urls() => [
    for (final tab in container.read(tabsControllerProvider).tabs) tab.url,
  ];

  setUp(() {
    db = createTestDatabase();
    container = ProviderContainer(overrides: testOverrides(database: db));
  });

  tearDown(() => container.dispose());

  test('restoring an empty session opens one start page', () async {
    await tabs().restoreSession();
    final state = container.read(tabsControllerProvider);
    expect(state.tabs, hasLength(1));
    expect(state.activeTab?.isStartPage, isTrue);
  });

  test('new tabs open right after the active one', () {
    final first = tabs().openTab(url: 'https://a.test/');
    tabs().openTab(url: 'https://c.test/');
    tabs().selectTab(first);
    tabs().openTab(url: 'https://b.test/');
    expect(urls(), ['https://a.test/', 'https://b.test/', 'https://c.test/']);
  });

  test('closing the active tab picks a neighbour of the same kind', () {
    tabs().openTab(url: 'https://a.test/');
    final privateTab = tabs().openTab(url: 'https://p.test/', isPrivate: true);
    final secondPrivate = tabs().openTab(
      url: 'https://q.test/',
      isPrivate: true,
    );
    tabs().closeTab(secondPrivate);
    expect(container.read(tabsControllerProvider).activeTabId, privateTab);
  });

  test('closing the last tab opens a start page, and undo restores it', () {
    final only = tabs().openTab(url: 'https://a.test/');
    final closed = tabs().closeTab(only)!;
    expect(urls(), ['']);
    tabs().restoreTab(closed);
    expect(urls(), ['https://a.test/']);
    expect(container.read(tabsControllerProvider).activeTabId, only);
  });

  test('closeAll closes one kind and restoreAll brings them back', () {
    tabs().openTab(url: 'https://a.test/');
    tabs().openTab(url: 'https://p.test/', isPrivate: true);
    tabs().openTab(url: 'https://q.test/', isPrivate: true);
    final closed = tabs().closeAll(isPrivate: true);
    expect(closed, hasLength(2));
    expect(urls(), ['https://a.test/']);
    tabs().restoreAll(closed);
    expect(urls(), hasLength(3));
  });

  test('visits are recorded for normal tabs only', () async {
    final normal = tabs().openTab(url: 'https://a.test/');
    final private = tabs().openTab(url: 'https://p.test/', isPrivate: true);
    tabs().onVisited(
      normal,
      url: 'https://a.test/ch-1',
      title: 'Ch 1',
      canGoBack: true,
      canGoForward: false,
    );
    tabs().onVisited(
      private,
      url: 'https://p.test/secret',
      title: 'S',
      canGoBack: false,
      canGoForward: false,
    );
    await Future<void>.delayed(Duration.zero);

    final history = await container
        .read(historyRepositoryProvider)
        .watch()
        .first;
    expect(history.map((entry) => entry.url), ['https://a.test/ch-1']);
    final tab = container.read(tabsControllerProvider).tabs.first;
    expect(tab.canGoBack, isTrue);
    expect(tab.title, 'Ch 1');
  });

  test('the saved session holds normal tabs only and restores them', () async {
    final a = tabs().openTab(url: 'https://a.test/');
    tabs().openTab(url: 'https://p.test/', isPrivate: true);
    tabs().setDesktopMode(a, enabled: true);
    tabs().selectTab(a);
    await tabs().saveNow();

    final saved = await container.read(tabSessionRepositoryProvider).load();
    expect(saved.map((tab) => tab.url), ['https://a.test/']);
    expect(saved.single.desktopMode, isTrue);
    expect(saved.single.isActive, isTrue);

    final next = ProviderContainer(overrides: testOverrides(database: db));
    addTearDown(next.dispose);
    await next.read(tabsControllerProvider.notifier).restoreSession();
    final restored = next.read(tabsControllerProvider);
    expect(restored.tabs.single.url, 'https://a.test/');
    expect(restored.tabs.single.desktopMode, isTrue);
    expect(restored.activeTabId, a);
  });
}
