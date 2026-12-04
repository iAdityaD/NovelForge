import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novelforge/engine_host/bridge/protocol.dart';

/// Guards rule 4 in CLAUDE.md: the Dart mirror must match protocol.ts.
void main() {
  final source = File('../engine/src/protocol.ts').readAsStringSync();

  int tsNumber(String name) {
    final match = RegExp('$name(?: =|:) (\\d+)').firstMatch(source);
    expect(match, isNotNull, reason: '$name not found in protocol.ts');
    return int.parse(match!.group(1)!);
  }

  String tsString(String name) {
    final match = RegExp("$name = '([^']+)'").firstMatch(source);
    expect(match, isNotNull, reason: '$name not found in protocol.ts');
    return match!.group(1)!;
  }

  test('protocol version matches', () {
    expect(protocolVersion, tsNumber('PROTOCOL_VERSION'));
  });

  test('handler and config names match', () {
    expect(engineHandlerName, tsString('HANDLER_NAME'));
    expect(engineConfigGlobal, tsString('CONFIG_GLOBAL'));
  });

  test('limits match', () {
    expect(EngineLimits.maxImages, tsNumber('maxImages'));
    expect(EngineLimits.maxUrlLength, tsNumber('maxUrlLength'));
    expect(EngineLimits.maxStringLength, tsNumber('maxStringLength'));
    expect(EngineLimits.maxNonceLength, tsNumber('maxNonceLength'));
    expect(EngineLimits.maxSignals, tsNumber('maxSignals'));
    expect(EngineLimits.maxApiNameLength, tsNumber('maxApiNameLength'));
    expect(EngineLimits.maxSelectorLength, tsNumber('maxSelectorLength'));
  });

  test('commands match', () {
    final list = RegExp(r'ENGINE_COMMANDS: [^=]+= \[([^\]]+)\]')
        .firstMatch(source)!
        .group(1)!;
    final tsCommands = RegExp("'([A-Za-z]+)'")
        .allMatches(list)
        .map((match) => match.group(1)!)
        .toSet();
    expect(
      EngineCommand.values.map((command) => command.wireName).toSet(),
      tsCommands,
    );
  });

  test('message types match', () {
    final union = RegExp(r'export type MessageType =([^;]+);')
        .firstMatch(source)!
        .group(1)!;
    final tsTypes = RegExp("'([A-Z_]+)'")
        .allMatches(union)
        .map((match) => match.group(1)!)
        .toSet();
    expect(
      EngineMessageType.values.map((type) => type.wireName).toSet(),
      tsTypes,
    );
  });
}
