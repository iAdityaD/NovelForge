import 'package:material_ui/material_ui.dart';

import '../../../ui/theme/tokens.dart';

/// Builds the image for a page; [attempt] changes on Retry.
typedef PageImageBuilder = ImageProvider Function(int attempt);

/// One chapter page: a numbered placeholder while loading, the image, or
/// an error with Retry and "Open original page" (UI_UX.md, Reader).
/// Reports the image's height-to-width ratio once known, so the vertical
/// reader can size the page before and after it loads.
class ReaderPage extends StatefulWidget {
  const ReaderPage({
    required this.index,
    required this.image,
    required this.fit,
    required this.onOpenOriginal,
    this.onAspect,
    this.light = false,
    super.key,
  });

  final int index;
  final PageImageBuilder image;
  final BoxFit fit;
  final VoidCallback onOpenOriginal;
  final ValueChanged<double>? onAspect;

  /// Light reader background, for placeholder contrast.
  final bool light;

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  ImageStream? _stream;
  ImageInfo? _info;
  Object? _error;
  int _attempt = 0;
  late final ImageStreamListener _listener = ImageStreamListener(
    _onImage,
    onError: (error, _) {
      if (mounted) setState(() => _error = error);
    },
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(ReaderPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) _resolve();
  }

  void _resolve() {
    final stream = widget
        .image(_attempt)
        .resolve(createLocalImageConfiguration(context));
    if (stream.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = stream..addListener(_listener);
  }

  void _onImage(ImageInfo info, bool synchronousCall) {
    final old = _info;
    final image = info.image;
    if (image.width > 0) widget.onAspect?.call(image.height / image.width);
    if (!mounted) {
      info.dispose();
      return;
    }
    setState(() {
      _info = info;
      _error = null;
    });
    old?.dispose();
  }

  void _retry() {
    setState(() {
      _error = null;
      _attempt++;
    });
    _resolve();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _info?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    if (info != null) {
      return Semantics(
        image: true,
        label: 'Page ${widget.index + 1}',
        child: RawImage(
          image: info.image,
          fit: widget.fit,
          width: double.infinity,
          height: double.infinity,
          filterQuality: FilterQuality.medium,
        ),
      );
    }
    final foreground = widget.light
        ? const Color(0x99000000)
        : const Color(0x99FFFFFF);
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Spacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.broken_image_outlined, color: foreground, size: 40),
              const SizedBox(height: Spacing.sm),
              Text(
                'Page ${widget.index + 1} did not load',
                style: TextStyle(color: foreground),
              ),
              const SizedBox(height: Spacing.md),
              Wrap(
                spacing: Spacing.sm,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _retry,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Retry'),
                  ),
                  TextButton(
                    onPressed: widget.onOpenOriginal,
                    child: const Text('Open original page'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${widget.index + 1}',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(color: foreground),
          ),
          const SizedBox(height: Spacing.md),
          SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: foreground),
          ),
        ],
      ),
    );
  }
}
