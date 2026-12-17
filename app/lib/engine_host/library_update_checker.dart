import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/library/library_status.dart';
import '../data/db/app_database.dart';
import '../data/repositories/library_repository.dart';
import '../data/repositories/update_settings_repository.dart';
import 'full_chapter_list.dart';
import 'page_analyzer.dart';

/// Where a check of the library for new chapters is.
sealed class UpdateCheckState {
  const UpdateCheckState();
}

class UpdateCheckIdle extends UpdateCheckState {
  const UpdateCheckIdle();
}

class UpdateCheckRunning extends UpdateCheckState {
  const UpdateCheckRunning({
    required this.done,
    required this.total,
    required this.current,
  });

  final int done;
  final int total;

  /// Name of the series being looked at.
  final String current;
}

class UpdateCheckFinished extends UpdateCheckState {
  const UpdateCheckFinished(this.result);

  final UpdateCheckResult result;
}

/// What one check found.
typedef UpdateCheckResult = ({
  int checked,
  int newChapters,
  List<String> failed,
  bool cancelled,
  DateTime at,
});

/// Reads one series page and returns its whole chapter list, or null when
/// the page gave none.
typedef SeriesListReader = Future<FullChapterList?> Function(
  LibraryTitle title,
);

/// Titles a check looks at: tracked, with a known series page, and (with
/// [skipFinished]) not completed or dropped.
List<LibraryTitle> titlesToCheck(
  List<LibraryTitle> titles, {
  required bool skipFinished,
}) => [
  for (final title in titles)
    if (title.trackUpdates &&
        title.titleUrl != null &&
        !(skipFinished &&
            (title.status == LibraryStatus.completed.wireName ||
                title.status == LibraryStatus.dropped.wireName)))
      title,
];

/// Whether an automatic check is due: never checked, or the last one is
/// older than [intervalHours].
bool updateCheckDue(DateTime? lastCheck, int intervalHours, DateTime now) =>
    lastCheck == null ||
    now.difference(lastCheck) >= Duration(hours: intervalHours);

/// Looks at each title's series page in turn and stores its chapter list.
/// Chapters not stored before become updates (D32). One page at a time,
/// so sites see no more than a reader paging through their library.
Future<UpdateCheckResult> checkLibrary(
  List<LibraryTitle> titles, {
  required LibraryRepository library,
  required SeriesListReader read,
  required void Function(int done, LibraryTitle current) onProgress,
  required bool Function() cancelled,
  DateTime Function() clock = DateTime.now,
}) async {
  var checked = 0;
  var found = 0;
  final failed = <String>[];
  for (final title in titles) {
    if (cancelled()) break;
    onProgress(checked, title);
    FullChapterList? list;
    try {
      list = await read(title);
    } on Object {
      list = null;
    }
    checked++;
    if (list == null || list.chapters.isEmpty) {
      failed.add(title.name);
      continue;
    }
    final before = {
      for (final chapter in await library.watchChapters(title.id).first)
        chapter.url,
    };
    await library.replaceChapters(
      title.id,
      list.chapters,
      keepMissing: !list.complete,
    );
    if (before.isNotEmpty) {
      found += list.chapters
          .where((chapter) => !before.contains(chapter.url))
          .length;
    }
  }
  return (
    checked: checked,
    newChapters: found,
    failed: failed,
    cancelled: cancelled(),
    at: clock(),
  );
}

/// Runs checks for the Updates screen and on app start.
class UpdateCheckController extends Notifier<UpdateCheckState> {
  bool _cancel = false;

  @override
  UpdateCheckState build() => const UpdateCheckIdle();

  /// Whether this build can read series pages off screen. The web build
  /// cannot (D32).
  bool get available => !kIsWeb;

  bool get running => state is UpdateCheckRunning;

  void cancel() => _cancel = true;

  /// Checks every title that is due for it. Does nothing while a check is
  /// running or where pages cannot be read off screen.
  Future<void> run() async {
    if (running || !available) return;
    _cancel = false;
    final library = ref.read(libraryRepositoryProvider);
    final settingsStore = ref.read(updateSettingsRepositoryProvider);
    final settings = await settingsStore.watch().first;
    final analyzer = ref.read(pageAnalyzerProvider);
    final titles = titlesToCheck(
      await library.watchAll().first,
      skipFinished: settings.skipFinished,
    );
    state = UpdateCheckRunning(
      done: 0,
      total: titles.length,
      current: titles.isEmpty ? '' : titles.first.name,
    );
    final result = await checkLibrary(
      titles,
      library: library,
      read: (title) => _readSeries(analyzer, title),
      onProgress: (done, current) => state = UpdateCheckRunning(
        done: done,
        total: titles.length,
        current: current.name,
      ),
      cancelled: () => _cancel,
    );
    await settingsStore.setLastCheck(result.at);
    state = UpdateCheckFinished(result);
  }

  /// Runs a check when automatic checks are on and the last one is older
  /// than the chosen interval.
  Future<void> runIfDue() async {
    if (!available) return;
    final settings = await ref
        .read(updateSettingsRepositoryProvider)
        .watch()
        .first;
    if (!settings.automatic) return;
    if (!updateCheckDue(
      settings.lastCheck,
      settings.intervalHours,
      DateTime.now(),
    )) {
      return;
    }
    await run();
  }

  static Future<FullChapterList?> _readSeries(
    PageAnalyzer analyzer,
    LibraryTitle title,
  ) async {
    final url = Uri.tryParse(title.titleUrl ?? '');
    if (url == null) return null;
    final analysis = await analyzer.analyze(url);
    final info = analysis?.title;
    if (analysis == null || info == null) return null;
    return fullChapterList(info, analyzer, pageUrl: analysis.url);
  }
}

final updateCheckProvider =
    NotifierProvider<UpdateCheckController, UpdateCheckState>(
      UpdateCheckController.new,
    );

/// Watched once by the app shell: an automatic check on start when due.
final startupUpdateCheckProvider = FutureProvider<void>(
  (ref) => ref.read(updateCheckProvider.notifier).runIfDue(),
);
