import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/engine_host/adblock/filter_set.dart';
import 'package:novelforge/engine_host/adblock/navigation_guard.dart';

void main() {
  final filters = FilterSet.parse(['||popads.example^\$popup\n']);
  final from = Uri.parse('https://www.reader.test/ch-1');

  NavigationBlockReason? decide(
    String to, {
    bool isPopup = false,
    bool hasGesture = true,
    bool isServerRedirect = false,
    bool adBlockOn = true,
    bool blockRedirects = true,
    Map<(String, String), bool> rules = const {},
  }) => decideNavigation(
    (
      from: from,
      to: Uri.parse(to),
      isPopup: isPopup,
      hasGesture: hasGesture,
      isServerRedirect: isServerRedirect,
    ),
    filters: filters,
    adBlockOn: adBlockOn,
    blockRedirects: blockRedirects,
    userRules: rules,
  );

  test('the same site is always fine', () {
    expect(decide('https://cdn.reader.test/x', hasGesture: false), isNull);
    expect(decide('https://reader.test/new', isPopup: true), isNull);
  });

  test('a tapped link to another site is fine', () {
    expect(decide('https://other.test/'), isNull);
    expect(decide('https://other.test/', isServerRedirect: true), isNull);
  });

  test('redirects without a tap and new windows are stopped', () {
    expect(
      decide('https://other.test/', hasGesture: false),
      NavigationBlockReason.noTap,
    );
    expect(
      decide('https://other.test/', isPopup: true),
      NavigationBlockReason.popup,
    );
    expect(
      decide('https://other.test/', hasGesture: false, blockRedirects: false),
      isNull,
    );
  });

  test('ad networks on the lists are stopped even after a tap', () {
    expect(
      decide('https://go.popads.example/x'),
      NavigationBlockReason.filterList,
    );
    expect(decide('https://go.popads.example/x', adBlockOn: false), isNull);
  });

  test('the user choice wins', () {
    expect(
      decide(
        'https://go.popads.example/x',
        rules: {('reader.test', 'popads.example'): true},
      ),
      isNull,
    );
    expect(
      decide(
        'https://other.test/',
        rules: {('reader.test', 'other.test'): false},
      ),
      NavigationBlockReason.userRule,
    );
  });

  test('other schemes are left to the browser', () {
    expect(decide('intent://x', hasGesture: false), isNull);
  });
}
