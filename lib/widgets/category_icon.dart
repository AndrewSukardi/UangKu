import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/assets/category_icons.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/theme/app_colors.dart';
import 'package:UangKu/theme/theme_extensions.dart';

IconData repaymentIcon({required bool isDebt}) =>
    isDebt ? PhosphorIconsRegular.arrowUp : PhosphorIconsRegular.arrowDown;

class TransactionIcon extends StatelessWidget {
  const TransactionIcon({
    super.key,
    required this.entry,
    required this.accent,
    this.size = AppDimensions.touchTarget,
  });

  final TransactionDetails<Wallet?> entry;
  final AppColorPair accent;
  final double size;

  @override
  Widget build(BuildContext context) {
    final category = entry.category;
    final fill = accent.container;
    final ink = context.colors.brightness == Brightness.dark
        ? context.colors.onSurface
        : accent.onContainer;
    final icon = IconBadge(
      background: fill,
      size: size,
      child: IconTheme(
        data: IconThemeData(color: ink, size: size * 0.55),
        child: switch (entry.tx.type) {
          TxType.transfer => TransferArrows(size: size * 0.6),
          TxType.income => const Icon(PhosphorIconsBold.arrowDownLeft),
          TxType.expense => const Icon(PhosphorIconsBold.arrowUpRight),
        },
      ),
    );
    if (entry.tx.type == TxType.transfer || category == null) return icon;

    final badge = Rect.fromCircle(
      center: Offset(size * 0.825, size * 0.825),
      radius: size * 0.25,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Let the actual row or dialog background show through the gap.
        ClipPath(clipper: _BadgeCutout(badge), child: icon),
        Positioned.fromRect(
          rect: badge.deflate(badge.width * 0.1),
          child: DecoratedBox(
            decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
            child: Center(
              child: IconTheme.merge(
                data: IconThemeData(color: ink),
                child: CategorySymbol(
                  item: CategoryWithIcon(category, entry.categoryIcon),
                  size: badge.width * 0.6,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BadgeCutout extends CustomClipper<Path> {
  const _BadgeCutout(this.badge);

  final Rect badge;

  @override
  Path getClip(Size size) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & size)
    ..addOval(badge);

  @override
  bool shouldReclip(_BadgeCutout oldClipper) => badge != oldClipper.badge;
}

class TransferArrows extends StatelessWidget {
  const TransferArrows({super.key, this.size = 24});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Stack(
      children: [
        Align(
          alignment: const Alignment(0.2, -1),
          child: Icon(PhosphorIconsBold.arrowUpRight, size: size * 0.6),
        ),
        Align(
          alignment: const Alignment(-0.2, 1),
          child: Icon(PhosphorIconsBold.arrowDownLeft, size: size * 0.6),
        ),
      ],
    ),
  );
}

class CategoryIcon extends StatelessWidget {
  const CategoryIcon({
    super.key,
    required this.item,
    required this.background,
    this.size = 48,
  });

  final CategoryWithIcon? item;
  final Color background;
  final double size;

  @override
  Widget build(BuildContext context) => IconBadge(
    background: background,
    size: size,
    child: CategorySymbol(item: item, size: size * 0.5),
  );
}

class CategorySymbol extends StatelessWidget {
  const CategorySymbol({
    super.key,
    required this.item,
    this.size = AppDimensions.iconSize,
  });

  final CategoryWithIcon? item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final glyph = CategoryGlyph.resolve(item?.icon?.value);
    final category = item?.category;
    // Refunds and custom categories can use the same emoji.
    if (glyph == CategoryGlyph.repayment &&
        category != null &&
        category.parentId == null) {
      final isDebt = category.type == CategoryType.expense;
      final kind = isDebt
          ? LoanEntryKind.repayDebt
          : LoanEntryKind.receiveRepayment;
      if (category.type == kind.categoryType &&
          category.name == kind.categoryName) {
        return Icon(repaymentIcon(isDebt: isDebt), size: size);
      }
    }
    return CategoryEmoji(glyph: glyph, size: size);
  }
}

class IconBadge extends StatelessWidget {
  const IconBadge({
    super.key,
    required this.background,
    required this.size,
    required this.child,
  });

  final Color background;
  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: context.glass == null
          ? background
          : background.withValues(alpha: background.a * .82),
      gradient: context.glass == null ? null : GlassStyle.sheen,
      borderRadius: AppDimensions.controlRadius,
    ),
    child: child,
  );
}

typedef _EmojiLayout = ({
  CategoryGlyph glyph,
  double size,
  double pixelRatio,
  Locale? locale,
});

class CategoryEmoji extends StatelessWidget {
  const CategoryEmoji({
    super.key,
    required this.glyph,
    this.size = AppDimensions.iconSize,
  });

  final CategoryGlyph glyph;
  final double size;

  static final _offsets = <_EmojiLayout, Future<Offset>>{};

  // A bad offscreen measurement can move an emoji to the edge of the badge.
  // Only correct small font bearings (up to 3 logical pixels at picker size).
  @visibleForTesting
  static Offset safeCorrection(Offset measured, double size) =>
      measured.distance <= size * 0.15 ? measured : Offset.zero;

  static TextStyle _textStyle(double size) => TextStyle(
    inherit: false,
    fontSize: size,
    height: 1,
    leadingDistribution: TextLeadingDistribution.even,
  );

  static Future<Offset> _measureOffset(_EmojiLayout layout) async {
    final painter = TextPainter(
      text: TextSpan(text: layout.glyph.emoji, style: _textStyle(layout.size)),
      textDirection: TextDirection.ltr,
      locale: layout.locale,
      maxLines: 1,
    );
    ui.Picture? picture;
    ui.Image? image;
    try {
      painter.layout();
      final textSize = painter.size;
      final margin = layout.size;
      final pixelRatio = layout.pixelRatio;
      final width = ((textSize.width + 2 * margin) * pixelRatio).ceil();
      final height = ((textSize.height + 2 * margin) * pixelRatio).ceil();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..scale(pixelRatio);
      painter.paint(canvas, Offset(margin, margin));
      picture = recorder.endRecording();
      image = await picture.toImage(width, height);
      final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (pixels == null) return Offset.zero;

      // Font metrics include transparent bearings and line space. Measure ink.
      var left = width;
      var top = height;
      var right = -1;
      var bottom = -1;
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          if (pixels.getUint8((y * width + x) * 4 + 3) == 0) continue;
          left = math.min(left, x);
          top = math.min(top, y);
          right = math.max(right, x);
          bottom = y;
        }
      }
      if (right < 0) return Offset.zero;

      final inkCenter = Offset(
        (left + right + 1) / (2 * pixelRatio) - margin,
        (top + bottom + 1) / (2 * pixelRatio) - margin,
      );
      final scale = math.min(1.0, layout.size / textSize.longestSide);
      return safeCorrection(
        (textSize.center(Offset.zero) - inkCenter) * scale,
        layout.size,
      );
    } finally {
      image?.dispose();
      picture?.dispose();
      painter.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = (
      glyph: glyph,
      size: size,
      pixelRatio: MediaQuery.devicePixelRatioOf(context),
      locale: Localizations.maybeLocaleOf(context),
    );
    final offset = _offsets.putIfAbsent(layout, () async {
      final measured = await _measureOffset(layout);
      _offsets[layout] = SynchronousFuture(measured);
      return measured;
    });

    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: ClipRect(
          child: FutureBuilder<Offset>(
            key: ValueKey(layout),
            future: offset,
            builder: (context, snapshot) => Transform.translate(
              offset: snapshot.data ?? Offset.zero,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: RichText(
                  text: TextSpan(
                    text: glyph.emoji,
                    style: _textStyle(
                      size,
                    ).copyWith(color: Theme.of(context).colorScheme.onSurface),
                  ),
                  locale: layout.locale,
                  textDirection: TextDirection.ltr,
                  maxLines: 1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
