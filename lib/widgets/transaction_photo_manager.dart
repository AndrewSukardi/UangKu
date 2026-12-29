part of 'transaction_photo.dart';

enum _PhotoAction { replace, scan, clear }

Future<void> showPhotoManager(
  BuildContext context, {
  required List<Uint8List> photos,
  required ValueChanged<List<Uint8List>> onChanged,
  VoidCallback? onClear,
  ValueChanged<int>? onReplace,
  ValueChanged<List<Uint8List>>? onScan,
}) async {
  FocusScope.of(context).unfocus();
  var current = photos;
  final glass = context.glass;
  final result = await showModalBottomSheet<(_PhotoAction, int)>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: glass == null ? null : Colors.transparent,
    shape: glass == null ? null : const RoundedRectangleBorder(),
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (_) {
      final manager = StatefulBuilder(
        builder: (context, update) => _ManagePhotosSheet(
          photos: current,
          onRemove: (index) {
            final remaining = [...current]..removeAt(index);
            onChanged(remaining);
            if (remaining.isEmpty) {
              Navigator.pop(context);
            } else {
              update(() => current = remaining);
            }
          },
          allowClear: onClear != null,
          canScan: onScan != null,
          canReplace: onReplace != null,
        ),
      );
      return glass == null
          ? manager
          : GlassPanel(
              style: glass,
              shape: const RoundedRectangleBorder(
                borderRadius: AppDimensions.sheetRadius,
              ),
              floating: true,
              child: manager,
            );
    },
  );
  if (!context.mounted || result == null) return;
  final (action, index) = result;
  switch (action) {
    case _PhotoAction.replace:
      onReplace?.call(index);
    case _PhotoAction.scan:
      onScan?.call([current[index]]);
    case _PhotoAction.clear:
      onClear?.call();
  }
}

class _ManagePhotosSheet extends StatelessWidget {
  const _ManagePhotosSheet({
    required this.photos,
    required this.onRemove,
    required this.allowClear,
    required this.canScan,
    required this.canReplace,
  });

  final List<Uint8List> photos;
  final ValueChanged<int> onRemove;
  final bool allowClear, canScan, canReplace;

  static const _visibleRows = 4;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final rowHeight =
        AppDimensions.space24 +
        MediaQuery.textScalerOf(context)
            .scale(AppDimensions.touchTarget)
            .clamp(AppDimensions.touchTarget, double.infinity);
    return SafeArea(
      top: false,
      child: Padding(
        padding: AppDimensions.formHorizontalPadding.copyWith(
          bottom: AppDimensions.space16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PickerGrabHandle(),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          context.tr('Manage photos'),
                          style: context.text.headlineSmall,
                        ),
                      ),
                      Text(
                        context.tr('{0} attached', [photos.length]),
                        style: context.text.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const PickerCloseButton(),
              ],
            ),
            const SizedBox(height: AppDimensions.space8),
            Flexible(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final scrolls =
                      photos.length > _visibleRows ||
                      photos.length * rowHeight > constraints.maxHeight;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: SizedBox(
                          height:
                              rowHeight * photos.length.clamp(1, _visibleRows),
                          child: ScrollConfiguration(
                            behavior: ScrollConfiguration.of(
                              context,
                            ).copyWith(scrollbars: false),
                            child: ListView.builder(
                              primary: false,
                              padding: EdgeInsets.zero,
                              itemExtent: rowHeight,
                              itemCount: photos.length,
                              itemBuilder: _row,
                            ),
                          ),
                        ),
                      ),
                      if (scrolls)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: AppDimensions.space4,
                          children: [
                            Icon(
                              PhosphorIconsBold.arrowsDownUp,
                              size: AppDimensions.space16,
                              color: colors.onSurfaceVariant,
                            ),
                            Flexible(
                              child: Text(
                                context.tr('Scroll for more'),
                                style: context.text.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  );
                },
              ),
            ),
            if (allowClear && photos.length > 1)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: context.extra.error.foreground,
                  ),
                  onPressed: () =>
                      Navigator.pop(context, (_PhotoAction.clear, 0)),
                  child: Text(context.tr('Remove all photos')),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, int index) {
    final jpeg = photos[index];
    final name = _photoName(context, index + 1);
    final error = context.extra.error;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: index == 0
            ? null
            : Border(top: BorderSide(color: context.colors.outlineVariant)),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: _thumbnailRadius,
              onTap: () => _openGallery(context, photos, index),
              child: Row(
                spacing: AppDimensions.space8 + AppDimensions.space4,
                children: [
                  SizedBox.square(
                    dimension: AppDimensions.touchTarget,
                    child: ClipRRect(
                      borderRadius: _thumbnailRadius,
                      child: _photoImage(jpeg, thumbnail: true),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.titleSmall,
                        ),
                        Text(
                          _photoSize(jpeg),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall?.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (canReplace || canScan)
            PopupMenuButton<_PhotoAction>(
              tooltip: context.tr('Photo options'),
              icon: const Icon(
                PhosphorIconsBold.dotsThree,
                size: AppDimensions.iconSize,
              ),
              onSelected: (action) => Navigator.pop(context, (action, index)),
              itemBuilder: (context) => [
                if (canReplace)
                  PopupMenuItem(
                    value: _PhotoAction.replace,
                    child: Text(context.tr('Replace photo')),
                  ),
                if (canScan)
                  PopupMenuItem(
                    value: _PhotoAction.scan,
                    child: Text(context.tr('Scan this receipt')),
                  ),
              ],
            ),
          IconButton(
            tooltip: context.tr('Remove photo'),
            onPressed: () => onRemove(index),
            padding: const EdgeInsets.all(AppDimensions.space4),
            icon: CircleAvatar(
              backgroundColor: error.container,
              foregroundColor: error.foreground,
              radius: AppDimensions.iconSize,
              child: const Icon(
                PhosphorIconsBold.trash,
                size: AppDimensions.iconSize,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
