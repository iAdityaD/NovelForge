/// Plain-language text for the engine's classification signals
/// (`engine/src/classify/classifier.ts`, describeSignals).
String describeSignal(String signal) {
  final separator = signal.indexOf(':');
  final key = separator < 0 ? signal : signal.substring(0, separator);
  final value = separator < 0 ? '' : signal.substring(separator + 1);
  return switch (key) {
    'pages' => '$value images look like pages',
    'canvas' => '$value pages drawn on canvas',
    'url' => 'Address looks like a chapter',
    'nav' => 'Has next or previous chapter links',
    'chapter_select' => 'Has a chapter picker',
    'title' => 'Title names a chapter',
    'text' => 'About $value characters of text',
    'chapter_links' => '$value links to chapters',
    'thumbnail_links' => '$value thumbnail links',
    _ => signal,
  };
}
