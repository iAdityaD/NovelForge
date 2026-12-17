import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'recipe_file.dart';

/// Recipe files larger than this are refused.
const int maxRecipeFileBytes = 2 * 1024 * 1024;

typedef RecipeDownloader = Future<String> Function(Uri url);

/// Fetches a recipe file the user added, sending no cookies and nothing
/// about the user. Throws [RecipeFileException] with a short reason.
Future<String> downloadRecipeFile(Uri url) async {
  if (kIsWeb) {
    throw const RecipeFileException('Recipe sources update in the Android app');
  }
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..userAgent = 'NovelForge';
  try {
    final request = await client.getUrl(url);
    final response = await request.close().timeout(const Duration(seconds: 30));
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw RecipeFileException('Server answered ${response.statusCode}');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(const Duration(seconds: 30))) {
      bytes.add(chunk);
      if (bytes.length > maxRecipeFileBytes) {
        throw const RecipeFileException('File is too large');
      }
    }
    return utf8.decode(bytes.takeBytes(), allowMalformed: true);
  } on SocketException {
    throw const RecipeFileException('No connection');
  } on TimeoutException {
    throw const RecipeFileException('Timed out');
  } on HttpException catch (error) {
    throw RecipeFileException(error.message);
  } finally {
    client.close(force: true);
  }
}
