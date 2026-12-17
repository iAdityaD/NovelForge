/// Reader mode for text chapters (D33): the engine's sanitized chapter
/// HTML (only p, h1-h4, em, strong, br, img, blockquote, hr) parsed into
/// plain blocks the app lays out itself. Nothing is rendered as HTML and
/// unknown tags are dropped, so a page cannot inject anything.
library;

/// A run of text with its emphasis.
class TextRun {
  const TextRun(this.text, {this.bold = false, this.italic = false});

  final String text;
  final bool bold;
  final bool italic;

  @override
  bool operator ==(Object other) =>
      other is TextRun &&
      other.text == text &&
      other.bold == bold &&
      other.italic == italic;

  @override
  int get hashCode => Object.hash(text, bold, italic);

  @override
  String toString() =>
      'TextRun(${bold ? 'b ' : ''}${italic ? 'i ' : ''}"$text")';
}

sealed class TextBlock {
  const TextBlock();
}

class ParagraphBlock extends TextBlock {
  const ParagraphBlock(this.runs, {this.quote = false});

  final List<TextRun> runs;

  /// Inside a blockquote.
  final bool quote;

  String get plainText => runs.map((run) => run.text).join();
}

class HeadingBlock extends TextBlock {
  const HeadingBlock(this.level, this.runs);

  /// 1 to 4.
  final int level;
  final List<TextRun> runs;

  String get plainText => runs.map((run) => run.text).join();
}

class ImageBlock extends TextBlock {
  const ImageBlock(this.url);

  final String url;
}

class RuleBlock extends TextBlock {
  const RuleBlock();
}

final _token = RegExp(
  r'<(/?)(p|h[1-4]|em|strong|blockquote|br|hr|img)((?:\s+src="[^"]*")?)\s*/?>',
  caseSensitive: false,
);
final _src = RegExp(r'src="([^"]*)"');

String _decode(String text) => text
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&nbsp;', '\u00a0')
    .replaceAll('&amp;', '&');

/// Parses the engine's sanitized chapter HTML into blocks.
List<TextBlock> parseTextBlocks(String html) {
  final blocks = <TextBlock>[];
  var runs = <TextRun>[];
  var bold = 0;
  var italic = 0;
  var quote = 0;
  int? heading;

  void addText(String raw) {
    final text = _decode(raw);
    if (text.isEmpty) return;
    final run = TextRun(text, bold: bold > 0, italic: italic > 0);
    // Merge with the previous run when the style is the same.
    if (runs.isNotEmpty &&
        runs.last.bold == run.bold &&
        runs.last.italic == run.italic) {
      runs[runs.length - 1] = TextRun(
        runs.last.text + run.text,
        bold: run.bold,
        italic: run.italic,
      );
    } else {
      runs.add(run);
    }
  }

  void flush() {
    final trimmed = _trimRuns(runs);
    runs = <TextRun>[];
    if (trimmed.isEmpty) return;
    final level = heading;
    blocks.add(
      level != null
          ? HeadingBlock(level, trimmed)
          : ParagraphBlock(trimmed, quote: quote > 0),
    );
  }

  var position = 0;
  for (final match in _token.allMatches(html)) {
    addText(html.substring(position, match.start));
    position = match.end;
    final closing = match.group(1) == '/';
    final tag = match.group(2)!.toLowerCase();
    switch (tag) {
      case 'p':
        flush();
      case 'h1' || 'h2' || 'h3' || 'h4':
        flush();
        heading = closing ? null : int.parse(tag.substring(1));
      case 'blockquote':
        flush();
        quote = closing ? (quote - 1).clamp(0, 99) : quote + 1;
      case 'strong':
        bold = closing ? (bold - 1).clamp(0, 99) : bold + 1;
      case 'em':
        italic = closing ? (italic - 1).clamp(0, 99) : italic + 1;
      case 'br':
        addText('\n');
      case 'hr':
        flush();
        blocks.add(const RuleBlock());
      case 'img':
        final url = _src.firstMatch(match.group(3) ?? '')?.group(1);
        final uri = url == null ? null : Uri.tryParse(_decode(url));
        if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
          flush();
          blocks.add(ImageBlock(uri.toString()));
        }
    }
  }
  addText(html.substring(position));
  flush();
  return blocks;
}

/// Runs without the spaces and line breaks around them; spaces inside are
/// collapsed except line breaks.
List<TextRun> _trimRuns(List<TextRun> runs) {
  final cleaned = [
    for (final run in runs)
      TextRun(
        run.text
            .replaceAll(RegExp(r'[ \t\r\f]+'), ' ')
            .replaceAll(RegExp(r' ?\n ?'), '\n'),
        bold: run.bold,
        italic: run.italic,
      ),
  ];
  while (cleaned.isNotEmpty && cleaned.first.text.trim().isEmpty) {
    cleaned.removeAt(0);
  }
  while (cleaned.isNotEmpty && cleaned.last.text.trim().isEmpty) {
    cleaned.removeLast();
  }
  if (cleaned.isEmpty) return cleaned;
  final first = cleaned.first;
  cleaned[0] = TextRun(
    first.text.trimLeft(),
    bold: first.bold,
    italic: first.italic,
  );
  final last = cleaned.last;
  cleaned[cleaned.length - 1] = TextRun(
    last.text.trimRight(),
    bold: last.bold,
    italic: last.italic,
  );
  return cleaned;
}

/// Words in [blocks], for the minutes-to-read estimate.
int wordCount(List<TextBlock> blocks) {
  var count = 0;
  for (final block in blocks) {
    final text = switch (block) {
      ParagraphBlock() => block.plainText,
      HeadingBlock() => block.plainText,
      _ => '',
    };
    count += RegExp(r'\S+').allMatches(text).length;
  }
  return count;
}
