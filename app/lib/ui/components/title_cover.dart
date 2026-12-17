import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/images/chapter_page_image.dart';
import '../../core/images/page_image_fetcher.dart';
import '../../data/db/app_database.dart';
import '../theme/tokens.dart';
import 'site_avatar.dart';

/// A title's cover, loaded with the site's session like reader pages, or a
/// tinted tile with the title's initials until a series page gave one.
class TitleCover extends ConsumerWidget {
  TitleCover({required LibraryTitle title, this.width = 112, super.key})
    : name = title.name,
      host = title.host,
      coverUrl = title.coverUrl,
      referer =
          title.coverReferer ?? title.titleUrl ?? 'https://${title.host}/';

  /// A series not in the library yet.
  const TitleCover.of({
    required this.name,
    required this.host,
    required this.coverUrl,
    required this.referer,
    this.width = 112,
    super.key,
  });

  final String name;
  final String host;
  final String? coverUrl;
  final String referer;
  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cover = coverUrl;
    final fallback = _Monogram(name: name, host: host);
    final radius = BorderRadius.circular(Radii.card - 4);
    if (cover == null) return ClipRRect(borderRadius: radius, child: fallback);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return ClipRRect(
      borderRadius: radius,
      child: Image(
        image: ResizeImage(
          ChapterPageImage(
            url: cover,
            referer: referer,
            fetch: ref.watch(pageImageFetcherProvider),
          ),
          width: (width * dpr).round(),
          policy: ResizeImagePolicy.fit,
          allowUpscaling: false,
        ),
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        gaplessPlayback: true,
        frameBuilder: (context, child, frame, synchronous) =>
            frame == null && !synchronous ? fallback : child,
        errorBuilder: (context, error, stack) => fallback,
      ),
    );
  }
}

class _Monogram extends StatelessWidget {
  const _Monogram({required this.name, required this.host});

  final String name;
  final String host;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final hue = hueForHost(name.isEmpty ? host : name);
    final top = HSLColor.fromAHSL(1, hue, 0.45, dark ? 0.32 : 0.72).toColor();
    final bottom = HSLColor.fromAHSL(
      1,
      (hue + 28) % 360,
      0.5,
      dark ? 0.22 : 0.6,
    ).toColor();
    final words = name
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .map((word) => word.characters.first.toUpperCase())
        .join();
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [top, bottom],
        ),
      ),
      // Scales with the cover, so small thumbnails keep the initials on
      // one line.
      child: FractionallySizedBox(
        widthFactor: 0.6,
        heightFactor: 0.4,
        child: FittedBox(
          child: Text(
            words.isEmpty ? '?' : words,
            maxLines: 1,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: dark
                  ? Colors.white.withValues(alpha: 0.9)
                  : Colors.black54,
              fontFamily: 'Sora',
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
