import '../../../core/url/address_input.dart';
import '../../../engine_host/bridge/engine_models.dart';

/// One chapter as the reader shows it, built from the engine's analysis of
/// the tab's page.
class ReaderChapter {
  const ReaderChapter({
    required this.url,
    required this.pages,
    this.titleName = '',
    this.chapterLabel = '',
    this.nextUrl,
    this.prevUrl,
    this.chapterListUrl,
    this.chapterNumber,
  });

  /// The chapter's pages, or null when the analysis has none the reader can
  /// show (text chapters, canvas readers, listings).
  static ReaderChapter? fromAnalysis(PageAnalysis? analysis) {
    if (analysis == null || analysis.kind != PageKind.chapterImages) {
      return null;
    }
    final extraction = analysis.extraction;
    if (extraction == null ||
        extraction.unsupportedReason != null ||
        extraction.pages.isEmpty) {
      return null;
    }
    return ReaderChapter(
      url: analysis.url,
      pages: extraction.pages,
      titleName: extraction.titleName ?? '',
      chapterLabel: extraction.chapterLabel ?? _numberLabel(extraction),
      nextUrl: extraction.next?.url,
      prevUrl: extraction.prev?.url,
      chapterListUrl: extraction.chapterList?.url,
      chapterNumber: extraction.chapterNumber,
    );
  }

  final String url;
  final List<ChapterPage> pages;
  final String titleName;
  final String chapterLabel;
  final String? nextUrl;
  final String? prevUrl;

  /// The series page ("all chapters" link), when the page has one.
  final String? chapterListUrl;
  final double? chapterNumber;

  String get host => displayHost(url);

  /// Top line in the reader: the title, else the site.
  String get heading => titleName.isNotEmpty ? titleName : host;

  /// Second line: the chapter label, else a page count.
  String get subheading =>
      chapterLabel.isNotEmpty ? chapterLabel : '${pages.length} pages';

  static String _numberLabel(ChapterExtraction extraction) {
    final number = extraction.chapterNumber;
    if (number == null) return '';
    final text = number == number.roundToDouble()
        ? number.toInt().toString()
        : number.toString();
    return 'Chapter $text';
  }
}

/// What the reader should show after the tab's analysis changes.
///
/// - Same page as [current]: the newer extraction (lazy pages arrive late).
/// - While [pendingUrl] is set (the user asked for another chapter): the
///   first readable chapter at a different URL than [current].
/// - Anything else (ads redirecting the tab, a title page): ignored, so
///   the reader never jumps somewhere the user did not ask for.
ReaderChapter? chapterAfterUpdate({
  required ReaderChapter? current,
  required String? pendingUrl,
  required PageAnalysis? analysis,
}) {
  final next = ReaderChapter.fromAnalysis(analysis);
  if (next == null) return null;
  if (current == null) return next;
  if (next.url == current.url) {
    return pendingUrl == null ? next : null;
  }
  return pendingUrl != null ? next : null;
}
