/// Host helpers for the ad-blocker. No public-suffix list ships with the
/// app (it would be another list to update), so the site of a host is an
/// approximation that is right for common domains.
library;

/// Second-level labels that act as public suffixes under a country code
/// (`example.co.uk`, `example.com.br`).
const _countrySecondLevels = {
  'ac',
  'co',
  'com',
  'edu',
  'gen',
  'go',
  'gob',
  'gov',
  'ltd',
  'me',
  'mil',
  'ne',
  'net',
  'or',
  'org',
  'plc',
  'web',
};

/// The site a host belongs to: `cdn.images.example.co.uk` → `example.co.uk`.
String siteOf(String host) {
  final labels = normalizeHost(host).split('.');
  if (labels.length <= 2) return labels.join('.');
  final last = labels[labels.length - 1];
  final second = labels[labels.length - 2];
  final take = last.length == 2 && _countrySecondLevels.contains(second)
      ? 3
      : 2;
  return labels.sublist(labels.length - take).join('.');
}

/// Lowercase, without a trailing dot or a leading `www.`.
String normalizeHost(String host) {
  var value = host.toLowerCase();
  if (value.endsWith('.')) value = value.substring(0, value.length - 1);
  if (value.startsWith('www.')) value = value.substring(4);
  return value;
}

/// Whether a request to [requestHost] is third-party on [pageHost].
bool isThirdParty(String requestHost, String pageHost) =>
    siteOf(requestHost) != siteOf(pageHost);

/// [host] and each parent domain: `a.b.example.com`, `b.example.com`,
/// `example.com`, `com`.
Iterable<String> hostSuffixes(String host) sync* {
  var value = host.toLowerCase();
  while (value.isNotEmpty) {
    yield value;
    final dot = value.indexOf('.');
    if (dot < 0) return;
    value = value.substring(dot + 1);
  }
}

/// Whether [host] is [domain] or one of its subdomains.
bool hostMatchesDomain(String host, String domain) =>
    host == domain || host.endsWith('.$domain');
