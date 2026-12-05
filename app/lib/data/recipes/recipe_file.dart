import 'dart:convert';

/// The recipe file format shared between phones and recipe sources
/// (ENGINE.md §7.3): JSON like
///
/// ```json
/// {"novelforge_recipes": 1, "name": "My sites",
///  "recipes": [{"hosts": ["read.example"], "pages": "div.strip",
///               "next": "a.next", "prev": "a.prev",
///               "chapters": "ul.chapters"}]}
/// ```
///
/// Every value is a CSS selector, never code. Anything else in the file is
/// ignored; recipes without a host or a selector are skipped.
const int recipeFileVersion = 1;

/// Most recipes read from one file.
const int maxRecipesPerFile = 5000;

/// Longest selector, as the engine takes it.
const int maxRecipeSelectorLength = 512;

const List<String> recipeFields = ['pages', 'next', 'prev', 'chapters'];

/// One recipe: the hosts it is for (without `www.`) and its selectors.
typedef FileRecipe = ({List<String> hosts, Map<String, String> selectors});

class RecipeFileException implements Exception {
  const RecipeFileException(this.message);
  final String message;

  @override
  String toString() => message;
}

final RegExp _host = RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)+$');

String? _cleanHost(Object? value) {
  if (value is! String) return null;
  var host = value.trim().toLowerCase();
  if (host.startsWith('www.')) host = host.substring(4);
  return host.length <= 253 && _host.hasMatch(host) ? host : null;
}

/// The recipes in [content]; throws [RecipeFileException] when it is not a
/// recipe file.
({String? name, List<FileRecipe> recipes}) parseRecipeFile(String content) {
  final Object? decoded;
  try {
    decoded = jsonDecode(content);
  } on FormatException {
    throw const RecipeFileException('Not a recipe file');
  }
  if (decoded is! Map || decoded['novelforge_recipes'] is! int) {
    throw const RecipeFileException('Not a recipe file');
  }
  if ((decoded['novelforge_recipes'] as int) > recipeFileVersion) {
    throw const RecipeFileException('Made for a newer NovelForge');
  }
  final list = decoded['recipes'];
  if (list is! List) throw const RecipeFileException('No recipes in the file');
  final recipes = <FileRecipe>[];
  for (final item in list.take(maxRecipesPerFile)) {
    if (item is! Map) continue;
    final hosts = [
      for (final host in (item['hosts'] is List ? item['hosts'] as List : []))
        ?_cleanHost(host),
    ];
    final selectors = <String, String>{
      for (final field in recipeFields)
        if (item[field] case final String value
            when value.trim().isNotEmpty &&
                value.length <= maxRecipeSelectorLength)
          field: value,
    };
    if (hosts.isNotEmpty && selectors.isNotEmpty) {
      recipes.add((hosts: hosts, selectors: selectors));
    }
  }
  final name = decoded['name'];
  return (
    name: name is String && name.trim().isNotEmpty
        ? name.trim().substring(0, name.trim().length.clamp(0, 80))
        : null,
    recipes: recipes,
  );
}

/// A recipe file for [recipes] (host → selectors).
String writeRecipeFile(
  Map<String, Map<String, String>> recipes, {
  String? name,
}) => const JsonEncoder.withIndent('  ').convert({
  'novelforge_recipes': recipeFileVersion,
  'name': ?name,
  'recipes': [
    for (final MapEntry(key: host, value: selectors) in recipes.entries)
      {
        'hosts': [host],
        ...selectors,
      },
  ],
});

/// Where to download [input] from: GitHub page links become their raw
/// file. Only https. Null when it is not a usable address.
Uri? recipeSourceUri(String input) {
  final uri = Uri.tryParse(input.trim());
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  final segments = uri.pathSegments;
  // github.com/<user>/<repo>/blob/<branch>/<path>
  if (uri.host == 'github.com' &&
      segments.length > 4 &&
      segments[2] == 'blob') {
    return Uri.https(
      'raw.githubusercontent.com',
      [segments[0], segments[1], ...segments.skip(3)].join('/'),
    );
  }
  return uri.removeFragment();
}
