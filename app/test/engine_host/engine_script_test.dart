import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/engine_host/bridge/protocol.dart';
import 'package:novelforge/engine_host/engine_script.dart';
import 'package:novelforge/engine_host/signal_labels.dart';

void main() {
  test('credentials are random and fit the engine config rules', () {
    final a = EngineCredentials.generate();
    final b = EngineCredentials.generate();
    expect(a.tabNonce, isNot(b.tabNonce));
    expect(
      a.tabNonce.length,
      inInclusiveRange(16, EngineLimits.maxNonceLength),
    );
    // Same rule as parseConfig in engine/src/protocol.ts.
    expect(RegExp(r'^[A-Za-z_$][\w$]{11,63}$').hasMatch(a.apiName), isTrue);
  });

  test('script sets the config global before the bundle', () {
    final credentials = EngineCredentials.generate();
    final source = credentials.scriptSource('/*bundle*/');
    const prefix = 'window.$engineConfigGlobal = ';
    expect(source, startsWith(prefix));
    final config = jsonDecode(
      source.substring(prefix.length, source.indexOf(';\n')),
    ) as Map<String, Object?>;
    expect(config, {
      'tabNonce': credentials.tabNonce,
      'apiName': credentials.apiName,
    });
    expect(source, endsWith('/*bundle*/'));
  });

  test('commands call the API function with the nonce', () {
    final credentials = EngineCredentials.generate();
    final source = credentials.commandSource(EngineCommand.analyze);
    expect(source, contains('window["${credentials.apiName}"]'));
    expect(source, contains('"${credentials.tabNonce}","analyze"'));
  });

  test('command arguments are passed as JSON literals', () {
    final credentials = EngineCredentials.generate();
    final source = credentials.commandSource(EngineCommand.setRule, {
      'content': 'div[data-x="</script>"]',
    });
    expect(
      source,
      contains(r'"setRule",{"content":"div[data-x=\"</script>\"]"}'),
    );
    expect(
      credentials.commandSource(EngineCommand.pickerStart, 'next'),
      contains('"pickerStart","next")'),
    );
  });

  test('signals read as plain language', () {
    expect(describeSignal('pages:9'), '9 images look like pages');
    expect(describeSignal('nav'), 'Has next or previous chapter links');
    expect(describeSignal('something_new'), 'something_new');
  });
}
