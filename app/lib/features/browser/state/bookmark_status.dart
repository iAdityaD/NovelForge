import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../data/repositories/bookmark_repository.dart';

part 'bookmark_status.g.dart';

/// Whether [url] is bookmarked, kept up to date.
@riverpod
Stream<bool> isBookmarked(Ref ref, String url) =>
    ref.watch(bookmarkRepositoryProvider).watchIsBookmarked(url);
