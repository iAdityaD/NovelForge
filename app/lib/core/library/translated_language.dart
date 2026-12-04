/// Language a library title is read in (add-to-library sheet). The first
/// ones are shown as chips, the rest in "Other".
enum TranslatedLanguage {
  english('en', 'English'),
  japanese('ja', 'Japanese'),
  korean('ko', 'Korean'),
  chinese('zh', 'Chinese'),
  spanish('es', 'Spanish'),
  portuguese('pt', 'Portuguese'),
  french('fr', 'French'),
  german('de', 'German'),
  italian('it', 'Italian'),
  russian('ru', 'Russian'),
  indonesian('id', 'Indonesian'),
  vietnamese('vi', 'Vietnamese'),
  thai('th', 'Thai'),
  arabic('ar', 'Arabic'),
  turkish('tr', 'Turkish'),
  hindi('hi', 'Hindi');

  const TranslatedLanguage(this.code, this.label);

  /// Stored in `library_titles.language`.
  final String code;
  final String label;

  /// Shown as chips; the others are under "Other".
  static const List<TranslatedLanguage> common = [english, japanese, korean];

  static TranslatedLanguage? fromCode(String? code) {
    for (final language in values) {
      if (language.code == code) return language;
    }
    return null;
  }
}
