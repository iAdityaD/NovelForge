import '../../../engine_host/bridge/engine_models.dart';

/// Height-to-width ratio assumed for a page until its size is known: a
/// typical manga page.
const double defaultPageAspect = 1.42;

/// The ratio the engine reported for [page], or the default. Clamped so a
/// broken size can't make a page vanish or fill kilometres.
double aspectHintFor(ChapterPage page) {
  final width = page.width;
  final height = page.height;
  if (width == null || height == null || width <= 0 || height <= 0) {
    return defaultPageAspect;
  }
  return (height / width).clamp(0.2, 40.0);
}

/// Page positions in the vertical reader. Every page is as wide as the
/// screen, so its height is width × ratio; ratios start as hints and are
/// replaced when each image loads.
class VerticalLayout {
  VerticalLayout(List<double> aspects) : aspects = List.of(aspects);

  final List<double> aspects;

  /// Space after every page (reader setting "Gap size").
  double gap = 0;

  int get length => aspects.length;

  /// Height of page [index] including the gap after it.
  double heightOf(int index, double width) => width * aspects[index] + gap;

  /// Scroll offset where page [index] starts.
  double offsetOf(int index, double width) {
    var offset = 0.0;
    for (var i = 0; i < index && i < aspects.length; i++) {
      offset += heightOf(i, width);
    }
    return offset;
  }

  /// The page covering [offset], or the last page past the end.
  int pageAt(double offset, double width) {
    var top = 0.0;
    for (var i = 0; i < aspects.length; i++) {
      top += heightOf(i, width);
      if (offset < top) return i;
    }
    return aspects.isEmpty ? 0 : aspects.length - 1;
  }

  /// Sets page [index]'s ratio. Returns how much taller the page became,
  /// so the reader can keep what the user is looking at in place.
  double update(int index, double aspect, double width) {
    if (index < 0 || index >= aspects.length) return 0;
    final clamped = aspect.clamp(0.2, 40.0);
    final delta = (clamped - aspects[index]) * width;
    aspects[index] = clamped;
    return delta;
  }
}
