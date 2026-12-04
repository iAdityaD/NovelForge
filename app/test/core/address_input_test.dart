import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/core/url/address_input.dart';

void main() {
  group('resolveAddressInput', () {
    test('keeps full http(s) URLs', () {
      expect(resolveAddressInput('https://a.test/ch-1'), 'https://a.test/ch-1');
      expect(resolveAddressInput('  http://a.test  '), 'http://a.test');
    });

    test('adds https to bare domains', () {
      expect(resolveAddressInput('example.com'), 'https://example.com');
      expect(
        resolveAddressInput('manga.example.co.uk/read/12?p=2'),
        'https://manga.example.co.uk/read/12?p=2',
      );
      expect(
        resolveAddressInput('example.com:8080/x'),
        'https://example.com:8080/x',
      );
    });

    test('uses http for localhost and IP addresses', () {
      expect(resolveAddressInput('localhost:3000'), 'http://localhost:3000');
      expect(
        resolveAddressInput('192.168.1.5/page'),
        'http://192.168.1.5/page',
      );
    });

    test('searches for plain words and sentences', () {
      expect(
        resolveAddressInput('solo leveling'),
        '${defaultSearchUrl}solo+leveling',
      );
      expect(resolveAddressInput('manhwa'), '${defaultSearchUrl}manhwa');
      expect(
        resolveAddressInput('what is 2+2?'),
        '${defaultSearchUrl}what+is+2%2B2%3F',
      );
    });

    test('never opens dangerous schemes', () {
      expect(
        resolveAddressInput('javascript:alert(1)'),
        startsWith(defaultSearchUrl),
      );
      expect(
        resolveAddressInput('file:///etc/passwd'),
        startsWith(defaultSearchUrl),
      );
      expect(
        resolveAddressInput('intent://x#Intent;end'),
        startsWith(defaultSearchUrl),
      );
    });

    test('returns empty for blank input', () {
      expect(resolveAddressInput('   '), '');
    });
  });

  test('displayHost strips www and falls back to the raw text', () {
    expect(displayHost('https://www.example.com/a/b'), 'example.com');
    expect(displayHost('https://read.example.com'), 'read.example.com');
    expect(displayHost('about:blank'), 'about:blank');
  });

  test('isRecordableUrl accepts only web pages', () {
    expect(isRecordableUrl('https://a.test/'), isTrue);
    expect(isRecordableUrl('about:blank'), isFalse);
    expect(isRecordableUrl('data:text/html,hi'), isFalse);
    expect(isRecordableUrl(''), isFalse);
  });
}
