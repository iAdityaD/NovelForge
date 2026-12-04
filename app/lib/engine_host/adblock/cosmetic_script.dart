import 'dart:convert';
import 'dart:math';

/// Builds the small scripts that put the hiding CSS into a page. The
/// style element gets a random id per app run so a page cannot target it
/// by a well-known name.
class CosmeticScript {
  CosmeticScript({Random? random})
    : _styleId =
          'nf${(random ?? Random.secure()).nextInt(1 << 32).toRadixString(36)}';

  final String _styleId;

  /// Replaces the page's hiding CSS with [css] (no-op when unchanged).
  String apply(String css) =>
      '(function(c){var d=document,s=d.getElementById(${jsonEncode(_styleId)});'
      'if(s&&s.textContent===c)return;if(s)s.remove();if(!c)return;'
      's=d.createElement("style");s.id=${jsonEncode(_styleId)};s.textContent=c;'
      '(d.head||d.documentElement).appendChild(s);})(${jsonEncode(css)});';

  /// Removes the hiding CSS (ad-blocker turned off on the site).
  String remove() => apply('');
}
