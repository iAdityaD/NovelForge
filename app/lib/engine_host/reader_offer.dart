import 'bridge/engine_models.dart';
import 'engine_results.dart';

/// Below this confidence the browser does not offer the reader.
const double readerConfidenceThreshold = 0.5;

/// From this confidence on the chip says "Reader ready" instead of asking
/// (UI_UX.md, Browser).
const double readerConfidentThreshold = 0.8;

/// What the browser can offer for a page the engine understood.
class ReaderOffer {
  const ReaderOffer({required this.analysis});

  final PageAnalysis analysis;

  PageKind get kind => analysis.kind;
  double get confidence => analysis.kindConfidence;
  ChapterExtraction? get extraction => analysis.extraction;
  int get pageCount => extraction?.pages.length ?? 0;
  int get uncertainCount => extraction?.uncertainCount ?? 0;
  int get pendingCount => extraction?.pendingCount ?? 0;
  bool get isConfident => confidence >= readerConfidentThreshold;

  /// "Ch. 12" when the chapter number is known.
  String? get shortChapter {
    final number = extraction?.chapterNumber;
    if (number == null) return null;
    final text = number == number.roundToDouble()
        ? number.toInt().toString()
        : number.toString();
    return 'Ch. $text';
  }

  /// "Chapter 12", the title, or a generic name.
  String get headline {
    final extraction = this.extraction;
    final label = extraction?.chapterLabel;
    if (label != null && label.isNotEmpty) return label;
    final title = extraction?.titleName;
    if (title != null && title.isNotEmpty) return title;
    return kind == PageKind.chapterText ? 'Text chapter' : 'Chapter';
  }
}

/// The reader offer for [state], or null when there is nothing to read.
ReaderOffer? readerOfferFor(TabEngineState? state) {
  final analysis = state?.analysis;
  if (analysis == null) return null;
  if (analysis.kindConfidence < readerConfidenceThreshold) return null;
  switch (analysis.kind) {
    case PageKind.chapterImages:
      final extraction = analysis.extraction;
      if (extraction == null ||
          extraction.unsupportedReason != null ||
          extraction.pages.length < 2) {
        return null;
      }
      return ReaderOffer(analysis: analysis);
    case PageKind.chapterText:
      return (analysis.textParagraphs ?? 0) >= 3
          ? ReaderOffer(analysis: analysis)
          : null;
    case PageKind.titleDetails:
    case PageKind.listing:
    case PageKind.other:
      return null;
  }
}

/// What the reader toggle can open when the user asks for reader mode
/// themselves: any page with chapter images or text, whatever the
/// confidence. Null when the engine found nothing to read.
ReaderOffer? manualReaderOfferFor(TabEngineState? state) {
  final automatic = readerOfferFor(state);
  if (automatic != null) return automatic;
  final analysis = state?.analysis;
  if (analysis == null) return null;
  final extraction = analysis.extraction;
  final hasPages =
      extraction != null &&
      extraction.unsupportedReason == null &&
      extraction.pages.isNotEmpty;
  final hasText = (analysis.textParagraphs ?? 0) > 0;
  return hasPages || hasText ? ReaderOffer(analysis: analysis) : null;
}
