import 'resource_type.dart';
import 'site_domain.dart';

/// Options the matcher does not implement. Rules that use them are left
/// out rather than applied half-way, because a half-applied `$redirect` or
/// `$csp` rule breaks pages instead of blocking ads.
const _unsupportedOptions = {
  'badfilter',
  'csp',
  'denyallow',
  'genericblock',
  'header',
  'permissions',
  'redirect',
  'redirect-rule',
  'removeheader',
  'removeparam',
  'replace',
  'rewrite',
  'sitekey',
  'to',
  'urltransform',
  'webrtc',
};

/// Cosmetic selector syntax that needs a script engine (uBlock procedural
/// filters, Adblock Plus extended CSS). These rules are left out.
final _proceduralSelector = RegExp(
  r':-abp-|:has-text\(|:matches-css|:matches-path|:matches-attr|:style\(|'
  r':xpath\(|:upward\(|:remove\(|:remove-attr|:remove-class|:min-text-length|'
  r':watch-attr|:others\(|:if\(|:if-not\(|:nth-ancestor\(|:contains\(',
);

/// Words too common in URLs to be a useful index key.
const _commonTokens = {'http', 'https', 'www', 'com', 'net', 'org', 'html'};

final _tokenPattern = RegExp('[a-z0-9%]{2,}');

/// One network rule (`||ads.example^$script,third-party`).
class NetworkRule {
  NetworkRule._({
    required this.text,
    required this.isException,
    required this.host,
    required this.pattern,
    required this.types,
    required this.excludedTypes,
    required this.thirdParty,
    required this.includeDomains,
    required this.excludeDomains,
    required this.matchCase,
  });

  /// The rule as written in the list, for the blocked-requests list.
  final String text;
  final bool isException;

  /// For `||host…` rules: the host. The rest of the pattern must match
  /// right after the host in the URL.
  final String? host;
  final String pattern;

  /// Null: every type except pages and popups.
  final Set<ResourceType>? types;
  final Set<ResourceType> excludedTypes;
  final bool? thirdParty;
  final List<String> includeDomains;
  final List<String> excludeDomains;
  final bool matchCase;

  RegExp? _regex;

  /// Rules that only say "this host" with no options or path.
  bool get isPlainHost =>
      host != null &&
      (pattern.isEmpty || pattern == '^') &&
      types == null &&
      excludedTypes.isEmpty &&
      thirdParty == null &&
      includeDomains.isEmpty &&
      excludeDomains.isEmpty;

  bool appliesToTypes(Set<ResourceType> requestTypes) {
    final positive = types;
    if (positive == null) {
      // Pages and popups are only matched by rules that name them.
      return requestTypes.any(
        (type) =>
            type != ResourceType.document &&
            type != ResourceType.popup &&
            !excludedTypes.contains(type),
      );
    }
    return requestTypes.any(
      (type) => positive.contains(type) && !excludedTypes.contains(type),
    );
  }

  bool appliesToPage(String pageHost, {required bool isThirdParty}) {
    final party = thirdParty;
    if (party != null && party != isThirdParty) return false;
    for (final domain in excludeDomains) {
      if (hostMatchesDomain(pageHost, domain)) return false;
    }
    if (includeDomains.isEmpty) return true;
    return includeDomains.any((domain) => hostMatchesDomain(pageHost, domain));
  }

  /// [url] is the whole URL; [afterHost] the part after the host (for host
  /// rules).
  bool matchesUrl(String url, String afterHost) {
    final regex = _regex ??= _compile();
    return regex.hasMatch(host == null ? url : afterHost);
  }

  RegExp _compile() {
    final buffer = StringBuffer();
    var body = pattern;
    if (host != null) {
      buffer.write('^');
    } else if (body.startsWith('||')) {
      buffer.write(r'^[a-z][a-z0-9+.\-]*://(?:[^/?#]*\.)?');
      body = body.substring(2);
    } else if (body.startsWith('|')) {
      buffer.write('^');
      body = body.substring(1);
    }
    var endAnchor = false;
    if (body.endsWith('|')) {
      endAnchor = true;
      body = body.substring(0, body.length - 1);
    }
    for (final char in body.split('')) {
      switch (char) {
        case '*':
          buffer.write('.*');
        case '^':
          buffer.write(r'(?:[^\w\-.%]|$)');
        default:
          buffer.write(RegExp.escape(char));
      }
    }
    if (endAnchor) buffer.write(r'$');
    return RegExp(buffer.toString(), caseSensitive: matchCase);
  }

  /// Parses one network rule line; null when it is not one the matcher
  /// supports.
  static NetworkRule? parse(String line) {
    var text = line;
    final isException = text.startsWith('@@');
    if (isException) text = text.substring(2);
    // Regular-expression rules are rare and slow; leave them out.
    if (text.startsWith('/') && text.endsWith('/') && text.length > 2) {
      return null;
    }
    var pattern = text;
    Set<ResourceType>? types;
    final excludedTypes = <ResourceType>{};
    bool? thirdParty;
    final includeDomains = <String>[];
    final excludeDomains = <String>[];
    var matchCase = false;
    final dollar = text.lastIndexOf(r'$');
    if (dollar >= 0 && !text.substring(dollar).contains('/')) {
      pattern = text.substring(0, dollar);
      for (final rawOption in text.substring(dollar + 1).split(',')) {
        final option = rawOption.trim().toLowerCase();
        if (option.isEmpty) return null;
        final negated = option.startsWith('~');
        final name = negated ? option.substring(1) : option;
        final equals = name.indexOf('=');
        final key = equals < 0 ? name : name.substring(0, equals);
        if (_unsupportedOptions.contains(key)) return null;
        if (key == 'domain' || key == 'from') {
          if (equals < 0) return null;
          for (final domain in name.substring(equals + 1).split('|')) {
            if (domain.isEmpty || domain.contains('*')) continue;
            if (domain.startsWith('~')) {
              excludeDomains.add(normalizeHost(domain.substring(1)));
            } else {
              includeDomains.add(normalizeHost(domain));
            }
          }
          continue;
        }
        if (key == 'third-party' || key == '3p') {
          thirdParty = !negated;
          continue;
        }
        if (key == 'first-party' || key == '1p') {
          thirdParty = negated;
          continue;
        }
        if (key == 'match-case') {
          matchCase = true;
          continue;
        }
        if (key == 'important' || key == 'all') continue;
        // Cosmetic exceptions are read by the parser, not the matcher.
        if (key == 'elemhide' ||
            key == 'generichide' ||
            key == 'ehide' ||
            key == 'ghide') {
          return null;
        }
        final type = ResourceType.fromOption(key);
        if (type == null) return null;
        if (negated) {
          excludedTypes.add(type);
        } else {
          (types ??= <ResourceType>{}).add(type);
        }
      }
    }
    if (pattern.isEmpty || pattern == '*') {
      // A rule that matches every URL only makes sense with a domain
      // option; even then, blocking everything on a site is left out.
      return null;
    }
    if (!matchCase) pattern = pattern.toLowerCase();
    String? host;
    if (pattern.startsWith('||')) {
      final match = RegExp(r'^\|\|([a-z0-9_\-]+(?:\.[a-z0-9_\-]+)+)')
          .firstMatch(pattern);
      if (match != null) {
        final rest = pattern.substring(match.end);
        if (rest.isEmpty || '^/:?|'.contains(rest[0])) {
          host = match.group(1);
          pattern = rest;
        }
      }
    }
    return NetworkRule._(
      text: line,
      isException: isException,
      host: host,
      pattern: pattern,
      types: types,
      excludedTypes: excludedTypes,
      thirdParty: thirdParty,
      includeDomains: includeDomains,
      excludeDomains: excludeDomains,
      matchCase: matchCase,
    );
  }

  /// The best index word in a pattern: a run of URL characters that cannot
  /// be part of a longer word in a matching URL. Null if there is none.
  String? indexToken() {
    final lower = pattern.toLowerCase();
    final start = lower.startsWith('|') ? '^' : '*';
    final end = lower.endsWith('|') ? '^' : '*';
    final padded = '$start${lower.replaceAll('|', '')}$end';
    String? best;
    for (final match in _tokenPattern.allMatches(padded)) {
      final before = padded[match.start - 1];
      final after = match.end < padded.length ? padded[match.end] : '*';
      if (before == '*' || after == '*') continue;
      final token = match.group(0)!;
      if (_commonTokens.contains(token)) continue;
      if (best == null || token.length > best.length) best = token;
    }
    return best;
  }
}

/// Why a request was blocked.
class BlockMatch {
  const BlockMatch(this.rule);
  final String rule;
}

/// Index of network rules: plain hosts in a set, other host rules by host,
/// the rest by a word they contain.
class _RuleIndex {
  final Set<String> plainHosts = <String>{};
  final Map<String, List<NetworkRule>> byHost = <String, List<NetworkRule>>{};
  final Map<String, List<NetworkRule>> byToken = <String, List<NetworkRule>>{};
  final List<NetworkRule> unindexed = <NetworkRule>[];

  int get size =>
      plainHosts.length +
      byHost.values.fold<int>(0, (sum, rules) => sum + rules.length) +
      byToken.values.fold<int>(0, (sum, rules) => sum + rules.length) +
      unindexed.length;

  void add(NetworkRule rule) {
    final host = rule.host;
    if (host != null) {
      if (rule.isPlainHost) {
        plainHosts.add(host);
      } else {
        (byHost[host] ??= <NetworkRule>[]).add(rule);
      }
      return;
    }
    final token = rule.indexToken();
    if (token == null) {
      unindexed.add(rule);
    } else {
      (byToken[token] ??= <NetworkRule>[]).add(rule);
    }
  }

  /// The first rule that matches, as its text.
  String? find(_Request request, {bool hostRulesOnly = false}) {
    for (final suffix in request.suffixes) {
      if (plainHosts.contains(suffix)) return '||$suffix^';
      final rules = byHost[suffix];
      if (rules == null) continue;
      for (final rule in rules) {
        if (request.matches(rule, request.afterHost)) return rule.text;
      }
    }
    if (hostRulesOnly) return null;
    for (final token in request.tokens) {
      final rules = byToken[token];
      if (rules == null) continue;
      for (final rule in rules) {
        if (request.matches(rule, '')) return rule.text;
      }
    }
    for (final rule in unindexed) {
      if (request.matches(rule, '')) return rule.text;
    }
    return null;
  }
}

class _Request {
  _Request({
    required this.url,
    required this.uri,
    required this.types,
    required this.pageHost,
  }) : host = uri.host.toLowerCase(),
       crossSite = isThirdParty(uri.host, pageHost);

  final String url;
  final Uri uri;
  final Set<ResourceType> types;
  final String pageHost;
  final String host;
  final bool crossSite;

  late final List<String> suffixes = hostSuffixes(host).toList();
  late final String lowerUrl = url.toLowerCase();
  late final Set<String> tokens = {
    for (final match in _tokenPattern.allMatches(lowerUrl)) match.group(0)!,
  };

  /// The URL after `host` (including any port, path and query).
  late final String afterHost = () {
    final scheme = lowerUrl.indexOf('://');
    final index = lowerUrl.indexOf(host, scheme < 0 ? 0 : scheme + 3);
    return index < 0 ? '' : url.substring(index + host.length);
  }();

  bool matches(NetworkRule rule, String afterHost) =>
      rule.appliesToTypes(types) &&
      rule.appliesToPage(pageHost, isThirdParty: crossSite) &&
      rule.matchesUrl(url, afterHost);
}

/// Hiding rules for one site.
class CosmeticRules {
  const CosmeticRules({
    required this.useGeneric,
    required this.genericExceptions,
    required this.siteSelectors,
  });

  /// False when the site turned generic hiding off (`$generichide`).
  final bool useGeneric;

  /// Generic selectors the site must not hide.
  final Set<String> genericExceptions;
  final List<String> siteSelectors;
}

/// Everything compiled from the enabled filter lists.
class FilterSet {
  FilterSet._();

  /// A set with no rules: blocks nothing, hides nothing.
  factory FilterSet.empty() => FilterSet._();

  /// Compiles Adblock Plus–style lists (EasyList, EasyPrivacy).
  factory FilterSet.parse(Iterable<String> lists) {
    final set = FilterSet._();
    for (final list in lists) {
      for (final rawLine in list.split('\n')) {
        set._addLine(rawLine.trim());
      }
    }
    set._genericSelectors.removeAll(set._genericRemoved);
    return set;
  }

  final _block = _RuleIndex();
  final _allow = _RuleIndex();

  /// Hosts allowed as a whole (`@@||site^$document`).
  final Set<String> _documentAllowHosts = <String>{};

  /// Hosts with generic hiding off (`$generichide`, `$elemhide`).
  final Set<String> _genericHideOffHosts = <String>{};
  final Set<String> _elementHideOffHosts = <String>{};

  final Set<String> _genericSelectors = <String>{};
  final Set<String> _genericRemoved = <String>{};
  final Map<String, List<String>> _siteSelectors = <String, List<String>>{};
  final Map<String, Set<String>> _siteExceptions = <String, Set<String>>{};

  int get networkRuleCount => _block.size + _allow.size;
  int get cosmeticRuleCount =>
      _genericSelectors.length +
      _siteSelectors.values.fold<int>(0, (sum, list) => sum + list.length);
  bool get isEmpty => networkRuleCount == 0 && cosmeticRuleCount == 0;

  /// Generic selectors (`##.ad-box`), hidden on every site.
  Iterable<String> get genericSelectors => _genericSelectors;

  void _addLine(String line) {
    if (line.isEmpty || line.startsWith('!') || line.startsWith('[')) return;
    final cosmetic = RegExp(r'#(@?)([?$%]?)#').firstMatch(line);
    if (cosmetic != null) {
      _addCosmetic(line, cosmetic);
      return;
    }
    if (line.startsWith('@@||')) _addPageException(line);
    final rule = NetworkRule.parse(line);
    if (rule == null) return;
    if (rule.isException) {
      _allow.add(rule);
    } else {
      _block.add(rule);
    }
  }

  /// `@@||site^$document`, `$generichide`, `$elemhide` exceptions.
  void _addPageException(String line) {
    if (!line.startsWith('@@||')) return;
    final match = RegExp(r'^@@\|\|([a-z0-9_\-]+(?:\.[a-z0-9_\-]+)+)\^?\$(.+)$')
        .firstMatch(line.toLowerCase());
    if (match == null) return;
    final host = normalizeHost(match.group(1)!);
    for (final option in match.group(2)!.split(',')) {
      switch (option.trim()) {
        case 'document':
          _documentAllowHosts.add(host);
        case 'generichide' || 'ghide':
          _genericHideOffHosts.add(host);
        case 'elemhide' || 'ehide':
          _elementHideOffHosts.add(host);
      }
    }
  }

  void _addCosmetic(String line, RegExpMatch separator) {
    // `#?#` extended CSS, `#$#` snippets and `#%#` scripts need a script
    // engine; only plain CSS selectors are used.
    if (separator.group(2)!.isNotEmpty) return;
    final isException = separator.group(1)!.isNotEmpty;
    final selector = line.substring(separator.end).trim();
    if (selector.isEmpty ||
        selector.startsWith('+js(') ||
        selector.startsWith('^') ||
        _proceduralSelector.hasMatch(selector) ||
        selector.contains('{')) {
      return;
    }
    final domains = line.substring(0, separator.start);
    final include = <String>[];
    final exclude = <String>[];
    for (final domain in domains.split(',')) {
      final value = domain.trim().toLowerCase();
      if (value.isEmpty || value.contains('*') || value.contains('/')) {
        continue;
      }
      if (value.startsWith('~')) {
        exclude.add(normalizeHost(value.substring(1)));
      } else {
        include.add(normalizeHost(value));
      }
    }
    if (domains.trim().isNotEmpty && include.isEmpty && exclude.isEmpty) {
      return;
    }
    if (isException) {
      if (include.isEmpty) {
        _genericRemoved.add(selector);
      } else {
        for (final host in include) {
          (_siteExceptions[host] ??= <String>{}).add(selector);
        }
      }
      return;
    }
    if (include.isEmpty) {
      _genericSelectors.add(selector);
    } else {
      for (final host in include) {
        (_siteSelectors[host] ??= <String>[]).add(selector);
      }
    }
    for (final host in exclude) {
      (_siteExceptions[host] ??= <String>{}).add(selector);
    }
  }

  /// Whether the whole site is allowed by the lists (`$document`).
  bool allowsPage(String pageHost) =>
      hostSuffixes(pageHost).any(_documentAllowHosts.contains);

  /// The rule that blocks a sub-request of a page on [pageHost], or null.
  /// With [hostRulesOnly], only rules naming the request's host count
  /// (used for images, which may be chapter pages).
  BlockMatch? matchRequest({
    required Uri url,
    required Set<ResourceType> types,
    required String pageHost,
    bool hostRulesOnly = false,
  }) {
    final request = _Request(
      url: url.toString(),
      uri: url,
      types: types,
      pageHost: pageHost.toLowerCase(),
    );
    final rule = _block.find(request, hostRulesOnly: hostRulesOnly);
    if (rule == null || _allow.find(request) != null) return null;
    return BlockMatch(rule);
  }

  /// The rule that marks a new window or a redirect to [url] as an ad.
  BlockMatch? matchNavigation({required Uri url, required String pageHost}) =>
      matchRequest(
        url: url,
        types: const {ResourceType.popup, ResourceType.document},
        pageHost: pageHost,
      );

  /// Hiding rules for a page on [host].
  CosmeticRules cosmeticFor(String host) {
    final suffixes = hostSuffixes(host.toLowerCase()).toList();
    final elementHideOff = suffixes.any(_elementHideOffHosts.contains);
    if (elementHideOff) {
      return const CosmeticRules(
        useGeneric: false,
        genericExceptions: {},
        siteSelectors: [],
      );
    }
    final exceptions = <String>{
      for (final suffix in suffixes) ...?_siteExceptions[suffix],
    };
    final selectors = <String>{
      for (final suffix in suffixes) ...?_siteSelectors[suffix],
    }..removeAll(exceptions);
    return CosmeticRules(
      useGeneric: !suffixes.any(_genericHideOffHosts.contains),
      genericExceptions: exceptions.intersection(_genericSelectors),
      siteSelectors: selectors.toList(),
    );
  }
}

/// CSS that hides [selectors]. Selectors go in small groups so one the
/// WebView does not understand only drops its own group.
String hidingCss(Iterable<String> selectors, {int groupSize = 40}) {
  final list = selectors.toList();
  final buffer = StringBuffer();
  for (var start = 0; start < list.length; start += groupSize) {
    final end = start + groupSize < list.length
        ? start + groupSize
        : list.length;
    buffer
      ..write(list.sublist(start, end).join(','))
      ..write('{display:none!important}\n');
  }
  return buffer.toString();
}
