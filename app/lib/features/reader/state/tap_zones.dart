import 'dart:ui';

import 'reader_settings.dart';

/// What a tap on the page does.
enum TapAction { previous, next, menu }

/// The action for a tap at [position] in a reader of [size] with [zones].
/// "Previous" and "next" are in reading order; the caller flips them for
/// right-to-left pages ([rtl]: left side goes forward).
///
/// - default: thirds across (paged) or down (long strip); middle = menu.
/// - none: every tap toggles the menu.
/// - L shaped: left column and top band back, right column and bottom
///   band forward; the centre is the menu.
/// - Kindle-ish: the left quarter goes back, the rest forward; a top band
///   is the menu.
/// - edge: narrow side edges turn pages; everything else is the menu.
TapAction tapActionAt(
  Offset position,
  Size size, {
  required TapZones zones,
  required bool verticalStrip,
  bool rtl = false,
}) {
  if (size.width <= 0 || size.height <= 0) return TapAction.menu;
  final x = position.dx / size.width;
  final y = position.dy / size.height;
  TapAction sideways(TapAction forLeft) {
    if (!rtl || forLeft == TapAction.menu) return forLeft;
    return forLeft == TapAction.next ? TapAction.previous : TapAction.next;
  }

  switch (zones) {
    case TapZones.none:
      return TapAction.menu;
    case TapZones.standard:
      if (verticalStrip) {
        if (y < 1 / 3) return TapAction.previous;
        if (y > 2 / 3) return TapAction.next;
        return TapAction.menu;
      }
      if (x < 1 / 3) return sideways(TapAction.previous);
      if (x > 2 / 3) return sideways(TapAction.next);
      return TapAction.menu;
    case TapZones.lShaped:
      if (x > 1 / 3 && x < 2 / 3 && y > 1 / 3 && y < 2 / 3) {
        return TapAction.menu;
      }
      if ((x <= 1 / 3 && y < 2 / 3) || y <= 1 / 3) {
        return sideways(TapAction.previous);
      }
      return sideways(TapAction.next);
    case TapZones.kindle:
      if (y < 0.12) return TapAction.menu;
      return x < 0.25 ? sideways(TapAction.previous) : sideways(TapAction.next);
    case TapZones.edge:
      if (x < 0.15) return sideways(TapAction.previous);
      if (x > 0.85) return sideways(TapAction.next);
      return TapAction.menu;
  }
}
