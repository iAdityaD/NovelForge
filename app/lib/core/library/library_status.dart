/// Where a title sits in the user's library (M4.5).
enum LibraryStatus {
  reading('reading', 'Reading'),
  paused('paused', 'Paused'),
  plan('plan', 'Plan to read'),
  completed('completed', 'Completed'),
  dropped('dropped', 'Dropped');

  const LibraryStatus(this.wireName, this.label);

  /// Stored in `library_titles.status`.
  final String wireName;
  final String label;

  /// Short tab label on the home page.
  String get tabLabel => this == plan ? 'Plan' : label;

  static LibraryStatus fromWire(String? value) {
    for (final status in values) {
      if (status.wireName == value) return status;
    }
    return reading;
  }
}

/// Key that identifies a title on a site: the host and the title name,
/// lower-cased, without punctuation. Chapter pages and title pages of the
/// same series give the same key.
String libraryTitleKey(String host, String name) {
  final cleanHost = host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  final cleanName = name
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();
  return '$cleanHost|$cleanName';
}
