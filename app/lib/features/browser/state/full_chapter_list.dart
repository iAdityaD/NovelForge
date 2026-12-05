import '../../../data/repositories/library_repository.dart';
import '../../../engine_host/bridge/engine_models.dart';
import '../../../engine_host/page_analyzer.dart';

/// A series' chapter list gathered from every page of a paginated list.
typedef FullChapterList = ({List<LibraryChapterInput> chapters, bool complete});

/// Loads the other pages of a series' chapter list ([TitleInfo.listPages],
/// same site, validated in the bridge) off screen, one at a time, and
/// merges their chapters with the ones on this page: no duplicates, newest
/// first by chapter number. [complete] is false when a page gave nothing,
/// so callers can keep chapters they already knew.
///
/// A list split over numbered buttons with no links ([TitleInfo.pager],
/// v6) is gathered by loading [pageUrl] off screen and letting the engine
/// press each button.
Future<FullChapterList> fullChapterList(
  TitleInfo title,
  PageAnalyzer analyzer, {
  required String pageUrl,
  String? userAgent,
}) async {
  final lists = <List<LibraryChapterInput>>[_inputs(title.chapters)];
  var complete = true;
  final pager = title.pager;
  if (title.listPages.isEmpty && pager != null && pager.count > 1) {
    final url = Uri.tryParse(pageUrl);
    CollectedChapters? collected;
    if (url != null) {
      try {
        collected = await analyzer.collectChapters(url, userAgent: userAgent);
      } on Object {
        collected = null;
      }
    }
    if (collected == null || !collected.complete) complete = false;
    lists.add(_inputs(collected?.chapters ?? const []));
  }
  for (final page in title.listPages) {
    final url = Uri.tryParse(page);
    PageAnalysis? analysis;
    if (url != null) {
      try {
        analysis = await analyzer.analyze(url, userAgent: userAgent);
      } on Object {
        analysis = null;
      }
    }
    final chapters = analysis?.title?.chapters ?? const <TitleChapterLink>[];
    if (chapters.isEmpty) complete = false;
    lists.add(_inputs(chapters));
  }
  return (chapters: mergeChapterInputs(lists), complete: complete);
}

List<LibraryChapterInput> _inputs(List<TitleChapterLink> chapters) => [
  for (final chapter in chapters)
    (url: chapter.url, label: chapter.label, number: chapter.number),
];
