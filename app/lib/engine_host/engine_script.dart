import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'bridge/protocol.dart';

part 'engine_script.g.dart';

/// Per-tab secrets handed to the engine with the bundle. Neither is ever
/// readable by the page: the engine deletes the config global at boot.
class EngineCredentials {
  EngineCredentials._(this.tabNonce, this.apiName);

  /// Fresh random credentials from a secure source.
  factory EngineCredentials.generate([Random? random]) {
    final source = random ?? Random.secure();
    String token(int length) {
      const alphabet =
          'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
      return List.generate(
        length,
        (_) => alphabet[source.nextInt(alphabet.length)],
      ).join();
    }

    return EngineCredentials._(token(32), '__nf_${token(20)}');
  }

  final String tabNonce;
  final String apiName;

  /// JavaScript that sets the config and runs [bundle] right after it.
  String scriptSource(String bundle) {
    final config = jsonEncode({'tabNonce': tabNonce, 'apiName': apiName});
    return 'window.$engineConfigGlobal = $config;\n$bundle';
  }

  /// JavaScript that sends [command] through the engine's API function.
  /// [argument] must be JSON-encodable; it is passed as a JSON literal, so
  /// it can never inject script.
  String commandSource(EngineCommand command, [Object? argument]) {
    final name = jsonEncode(apiName);
    final nonce = jsonEncode(tabNonce);
    final wire = jsonEncode(command.wireName);
    final extra = argument == null ? '' : ',${jsonEncode(argument)}';
    return '(function(){var f=window[$name];'
        'if(typeof f==="function")f($nonce,$wire$extra);})();';
  }
}

/// The engine bundle from the app's assets, or null when it is not bundled
/// (tests, or a build that skipped `scripts/sync_engine.sh`).
@Riverpod(keepAlive: true)
Future<String?> engineBundle(Ref ref) async {
  try {
    final source = await rootBundle.loadString('assets/engine/engine.js');
    return source.trim().isEmpty ? null : source;
  } on Object {
    return null;
  }
}
