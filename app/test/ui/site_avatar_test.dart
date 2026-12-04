import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/ui/components/site_avatar.dart';

void main() {
  test('hueForHost is stable and case-insensitive', () {
    expect(hueForHost('read.test'), hueForHost('READ.test'));
    expect(hueForHost('read.test'), inInclusiveRange(0, 359));
    expect(hueForHost('a.test'), isNot(hueForHost('b.test')));
  });

  test('monogramForHost picks the site name, not www or the TLD', () {
    expect(monogramForHost('www.example.com'), 'E');
    expect(monogramForHost('m.mangasite.org'), 'M');
    expect(monogramForHost('reader.example.co'), 'E');
    expect(monogramForHost('localhost'), 'L');
    expect(monogramForHost(''), '•');
  });
}
