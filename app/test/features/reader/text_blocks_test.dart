import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/features/reader/state/text_blocks.dart';

void main() {
  test('paragraphs, headings and emphasis', () {
    final blocks = parseTextBlocks(
      '<h2>Chapter 40</h2> <p>It was <em>quiet</em>, <strong>too</strong> '
      'quiet.</p> <p>Lin &amp; Wei &lt;3</p>',
    );
    expect(blocks, hasLength(3));
    final heading = blocks[0] as HeadingBlock;
    expect(heading.level, 2);
    expect(heading.plainText, 'Chapter 40');
    final first = blocks[1] as ParagraphBlock;
    expect(first.runs, const [
      TextRun('It was '),
      TextRun('quiet', italic: true),
      TextRun(', '),
      TextRun('too', bold: true),
      TextRun(' quiet.'),
    ]);
    expect((blocks[2] as ParagraphBlock).plainText, 'Lin & Wei <3');
  });

  test('line breaks, quotes, rules and web images only', () {
    final blocks = parseTextBlocks(
      '<p>One<br>Two</p><blockquote><p>Said</p></blockquote><hr>'
      '<img src="https://cdn.test/a.jpg"><img src="javascript:x">',
    );
    expect((blocks[0] as ParagraphBlock).plainText, 'One\nTwo');
    expect((blocks[1] as ParagraphBlock).quote, isTrue);
    expect(blocks[2], isA<RuleBlock>());
    expect((blocks[3] as ImageBlock).url, 'https://cdn.test/a.jpg');
    expect(blocks, hasLength(4));
  });

  test('text outside paragraphs and unknown tags still reads', () {
    final blocks = parseTextBlocks('Loose text <script>x</script> here');
    expect(blocks, hasLength(1));
    expect(
      (blocks.single as ParagraphBlock).plainText,
      'Loose text <script>x</script> here',
    );
  });

  test('word count', () {
    expect(wordCount(parseTextBlocks('<p>a b c</p><h1>d</h1>')), 4);
  });
}
