import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:image_picker/image_picker.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/theme/app_colors.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/widgets/picker_sheet_header.dart';

part 'transaction_photo_gallery.dart';
part 'transaction_photo_manager.dart';

Future<({ImageSource source, bool scan})?> choosePhotoSource(
  BuildContext context, {
  required bool canScan,
}) {
  var scan = false;
  return showPickerSheet<({ImageSource source, bool scan})>(
    context: context,
    builder: (context) {
      final colors = context.colors;
      Widget sourceButton(ImageSource source, IconData icon, String label) {
        final camera = source == ImageSource.camera;
        return TextButton(
          style:
              TextButton.styleFrom(
                backgroundColor: camera
                    ? colors.primaryContainer
                    : context.controlColor,
                foregroundColor: camera
                    ? colors.onPrimaryContainer
                    : colors.onSurface,
                side: BorderSide(
                  color: camera ? colors.primary : colors.outlineVariant,
                ),
                shape: const RoundedRectangleBorder(
                  borderRadius: AppDimensions.controlRadius,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.space8,
                  vertical: AppDimensions.space24,
                ),
                textStyle: context.text.titleSmall,
              ).copyWith(
                backgroundBuilder: context.glass?.buttonLayer(
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppDimensions.controlRadius,
                  ),
                ),
              ),
          onPressed: () => Navigator.pop(context, (source: source, scan: scan)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: AppDimensions.space8,
            children: [
              CircleAvatar(
                radius: AppDimensions.space24,
                backgroundColor: camera
                    ? colors.surface
                    : colors.surfaceContainer,
                foregroundColor: camera
                    ? context.extra.primaryAction
                    : colors.onSurface,
                child: Icon(icon, size: AppDimensions.space24),
              ),
              Text(label, textAlign: TextAlign.center),
            ],
          ),
        );
      }

      final rows = [
        if (canScan)
          StatefulBuilder(
            builder: (context, update) => MergeSemantics(
              child: PickerChoiceRow(
                leading: const Icon(PhosphorIconsBold.scan),
                title: Text(context.tr('Scan receipt')),
                detail: Text(context.tr('Suggest amount and merchant')),
                trailing: Switch(
                  value: scan,
                  activeTrackColor: colors.primary,
                  activeThumbColor: colors.surface,
                  onChanged: (value) => update(() => scan = value),
                ),
                onTap: () => update(() => scan = !scan),
              ),
            ),
          ),
        FormFieldPair.actions(
          leading: sourceButton(
            ImageSource.camera,
            PhosphorIconsBold.camera,
            context.tr('Take a photo'),
          ),
          trailing: sourceButton(
            ImageSource.gallery,
            PhosphorIconsBold.images,
            context.tr('Choose from gallery'),
          ),
        ),
      ];
      return PickerSheetBody(
        title: context.tr('Attach photo'),
        child: PickerChoiceList(
          itemCount: rows.length,
          itemBuilder: (_, index) => rows[index],
        ),
      );
    },
  );
}

class PhotoAttachments extends StatelessWidget {
  const PhotoAttachments({
    super.key,
    required this.photos,
    this.limitReached = false,
    this.onAdd,
    this.onClear,
    this.onReplace,
    this.onChanged,
    this.onScan,
  });

  final List<Uint8List> photos;
  final bool limitReached;
  final VoidCallback? onAdd, onClear;
  final ValueChanged<int>? onReplace;
  final ValueChanged<List<Uint8List>>? onChanged, onScan;

  @override
  Widget build(BuildContext context) {
    final editable = onChanged != null;
    final title = Text(
      photos.length == 1 ? context.tr('Photo') : context.tr('Photos'),
      style: editable ? context.text.labelSmall : context.text.labelMedium,
    );
    final count = Text(
      limitReached
          ? context.tr('{0} attached · Limit reached', [photos.length])
          : context.tr('{0} attached', [photos.length]),
      style: context.text.labelSmall?.copyWith(
        color: context.extra.primaryAction,
      ),
    );
    final strip = _PhotoStrip(photos: photos);
    final actions = [
      if (editable)
        ElevatedButton.icon(
          style: AppTheme.sectionButton(context),
          onPressed: () => showPhotoManager(
            context,
            photos: photos,
            onChanged: onChanged!,
            onClear: onClear,
            onReplace: onReplace,
            onScan: onScan,
          ),
          icon: const Icon(
            PhosphorIconsBold.slidersHorizontal,
            size: AppDimensions.space16,
          ),
          label: Text(context.tr('Manage')),
        ),
      if (onAdd != null && !limitReached)
        Tooltip(
          message: context.tr('Add {0}', [context.tr('photo')]),
          child: ElevatedButton.icon(
            style: AppTheme.sectionButton(context),
            onPressed: onAdd,
            icon: const Icon(
              PhosphorIconsBold.cameraPlus,
              size: AppDimensions.space16,
            ),
            label: Text(context.tr('Add')),
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: editable ? AppDimensions.space4 : AppDimensions.space8,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppDimensions.space8,
                children: [
                  if (editable) ...[
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppDimensions.space8,
                      children: [title, count],
                    ),
                    Wrap(spacing: AppDimensions.space8, children: actions),
                  ] else ...[
                    title,
                    count,
                  ],
                ],
              ),
            ),
            if (onClear != null)
              IconButton(
                tooltip: context.tr('Remove all photos'),
                onPressed: onClear,
                icon: const Icon(
                  PhosphorIconsBold.x,
                  size: AppDimensions.iconSize,
                ),
              ),
          ],
        ),
        if (!editable)
          strip
        else
          FormFieldSurface(
            child: Padding(
              padding: const EdgeInsets.all(AppDimensions.space16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppDimensions.space8 + AppDimensions.space4,
                children: [
                  strip,
                  Text(
                    context.tr(
                      'Tap a photo to preview it. Use Manage to see all photos.',
                    ),
                    style: context.text.bodySmall?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  if (onScan != null)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        backgroundColor: context.colors.primaryContainer,
                        foregroundColor: context.colors.onPrimaryContainer,
                        textStyle: context.text.labelMedium,
                      ),
                      onPressed: () => onScan!(photos),
                      icon: const Icon(PhosphorIconsBold.scan),
                      label: Text(
                        photos.length == 1
                            ? context.tr('Scan receipt')
                            : context.tr('Scan all {0} receipts', [
                                photos.length,
                              ]),
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
