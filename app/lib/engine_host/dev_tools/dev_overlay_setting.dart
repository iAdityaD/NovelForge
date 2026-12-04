import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'dev_overlay_setting.g.dart';

/// Whether pages show the engine's developer overlay. In memory for now;
/// persisted with the settings repository.
@Riverpod(keepAlive: true)
class DevOverlayEnabled extends _$DevOverlayEnabled {
  @override
  bool build() => false;

  void set({required bool enabled}) => state = enabled;
}
