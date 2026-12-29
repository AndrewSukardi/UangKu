part of 'transaction_photo.dart';

const _thumbnailRadius = BorderRadius.all(
  Radius.circular(AppDimensions.space16),
);

// The stored JPEG has no original file name or gallery path.
String _photoName(BuildContext context, int number) =>
    '${context.tr('Photo')}_${number.toString().padLeft(2, '0')}.jpg';

String _photoSize(Uint8List jpeg) =>
    '${(jpeg.lengthInBytes / 1024).toStringAsFixed(1)} KB';

Widget _photoImage(Uint8List jpeg, {bool thumbnail = false}) => Image(
  image: thumbnail
      ? ResizeImage(
          MemoryImage(jpeg),
          width: 256,
          height: 256,
          policy: ResizeImagePolicy.fit,
        )
      : MemoryImage(jpeg),
  fit: thumbnail ? BoxFit.cover : BoxFit.contain,
  excludeFromSemantics: true,
  errorBuilder: (context, error, stack) => Center(
    child: thumbnail
        ? Icon(
            PhosphorIconsBold.imageBroken,
            semanticLabel: context.tr('Photo unavailable'),
          )
        : Text(context.tr('Photo unavailable')),
  ),
);

class _PhotoStrip extends StatelessWidget {
  const _PhotoStrip({required this.photos});

  final List<Uint8List> photos;
  static const slots = 4;

  @override
  Widget build(BuildContext context) => Row(
    spacing: AppDimensions.space8,
    children: [
      for (var i = 0; i < slots; i++)
        if (i < photos.length)
          Expanded(
            child: AspectRatio(
              aspectRatio: 1,
              child: _Thumbnail(
                jpeg: photos[i],
                index: i,
                more: i == slots - 1 ? photos.length - slots : 0,
                onTap: () => _openGallery(context, photos, i),
              ),
            ),
          )
        else
          const Spacer(),
    ],
  );
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({
    super.key,
    required this.jpeg,
    required this.index,
    required this.onTap,
    this.more = 0,
    this.selected,
  });

  final Uint8List jpeg;
  final int index, more;
  final VoidCallback onTap;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final name = _photoName(context, index + 1);
    final label = "${context.tr('View photo')}, $name";
    return Semantics(
      label: more > 0 ? '$label, +$more' : label,
      selected: selected,
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: context.colors.surfaceContainer,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: _thumbnailRadius,
          side: selected == true
              ? BorderSide(color: context.colors.primary, width: 2)
              : BorderSide.none,
        ),
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _photoImage(jpeg, thumbnail: true),
              if (more > 0)
                ColoredBox(
                  color: AppColors.dark.scrim,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '+$more',
                        style: AppTheme.dark.textTheme.titleLarge,
                      ),
                    ),
                  ),
                )
              else if (selected == false)
                ColoredBox(color: AppColors.light.scrim),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _openGallery(
  BuildContext context,
  List<Uint8List> photos,
  int index,
) => showDialog<void>(
  context: context,
  useSafeArea: false,
  animationStyle: AppMotion.sheet(context),
  builder: (_) => Theme(
    data: AppTheme.dark,
    child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: _PhotoGallery(photos: photos, initialIndex: index),
    ),
  ),
);

class _PhotoGallery extends StatefulWidget {
  const _PhotoGallery({required this.photos, required this.initialIndex});

  final List<Uint8List> photos;
  final int initialIndex;

  @override
  State<_PhotoGallery> createState() => _PhotoGalleryState();
}

class _PhotoGalleryState extends State<_PhotoGallery> {
  late int _index = widget.initialIndex;
  late final _pages = PageController(initialPage: _index);
  final _zoom = TransformationController();
  final _selected = GlobalKey();
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _zoom.addListener(_syncZoom);
    _revealSelected(animate: false);
  }

  @override
  void dispose() {
    _pages.dispose();
    _zoom.dispose();
    super.dispose();
  }

  void _syncZoom() {
    final zoomed = _zoom.value.getMaxScaleOnAxis() > 1.001;
    if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
  }

  void _revealSelected({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final thumbnail = _selected.currentContext;
      if (thumbnail == null) return;
      Scrollable.ensureVisible(
        thumbnail,
        alignment: .5,
        duration: animate ? AppMotion.transitionFor(context) : Duration.zero,
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _goTo(int index) {
    _zoom.value = Matrix4.identity();
    final duration = AppMotion.transitionFor(context);
    if (duration == Duration.zero || (index - _index).abs() != 1) {
      _pages.jumpToPage(index);
    } else {
      _pages.animateToPage(
        index,
        duration: duration,
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    final multiple = photos.length > 1;
    final position = context.tr('{0} of {1}', [_index + 1, photos.length]);
    final size = _photoSize(photos[_index]);
    final buttonStyle =
        IconButton.styleFrom(
          minimumSize: const Size.square(AppDimensions.touchTarget),
          foregroundColor: context.colors.onSurface,
          backgroundColor: context.controlColor,
          side: BorderSide(color: context.colors.outlineVariant),
        ).copyWith(
          backgroundBuilder: context.glass?.buttonLayer(
            shape: const CircleBorder(),
          ),
        );
    return Dialog.fullscreen(
      backgroundColor: AppColors.darkBackground.withValues(alpha: .94),
      child: SafeArea(
        minimum: const EdgeInsets.symmetric(vertical: AppDimensions.space16),
        child: Column(
          spacing: AppDimensions.space8,
          children: [
            Padding(
              padding: AppDimensions.formHorizontalPadding,
              child: Row(
                spacing: AppDimensions.space8,
                children: [
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _photoName(context, _index + 1),
                            style: context.text.titleSmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '$position · $size',
                            style: context.text.bodySmall?.copyWith(
                              color: context.colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  CloseButton(style: buttonStyle),
                ],
              ),
            ),
            Expanded(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  InteractiveViewer(
                    transformationController: _zoom,
                    panEnabled: _zoomed,
                    maxScale: 8,
                    child: PageView.builder(
                      controller: _pages,
                      physics: _zoomed
                          ? const NeverScrollableScrollPhysics()
                          : null,
                      itemCount: photos.length,
                      onPageChanged: (index) {
                        setState(() => _index = index);
                        _revealSelected(animate: true);
                      },
                      itemBuilder: (context, index) => Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: multiple
                              ? AppDimensions.touchTarget + AppDimensions.space8
                              : AppDimensions.space16,
                        ),
                        child: Center(
                          child: ClipRRect(
                            borderRadius: AppDimensions.cardRadius,
                            child: _photoImage(photos[index]),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (multiple)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppDimensions.space4,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            style: buttonStyle,
                            tooltip: context.tr('Previous {0}', [
                              context.tr('photo'),
                            ]),
                            onPressed: _index > 0
                                ? () => _goTo(_index - 1)
                                : null,
                            icon: const Icon(PhosphorIconsBold.caretLeft),
                          ),
                          IconButton(
                            style: buttonStyle,
                            tooltip: context.tr('Next {0}', [
                              context.tr('photo'),
                            ]),
                            onPressed: _index < photos.length - 1
                                ? () => _goTo(_index + 1)
                                : null,
                            icon: const Icon(PhosphorIconsBold.caretRight),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (multiple)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: AppDimensions.formHorizontalPadding,
                child: Row(
                  spacing: AppDimensions.space8,
                  children: [
                    for (var i = 0; i < photos.length; i++)
                      SizedBox.square(
                        dimension: AppDimensions.touchTarget,
                        child: _Thumbnail(
                          key: i == _index ? _selected : null,
                          jpeg: photos[i],
                          index: i,
                          selected: i == _index,
                          onTap: () => _goTo(i),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
