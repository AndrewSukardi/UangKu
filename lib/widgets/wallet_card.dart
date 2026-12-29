import 'package:UangKu/l10n/app_language.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:intl/intl.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/widgets/count_up_text.dart';
import 'package:UangKu/widgets/wallet_icon.dart';

final NumberFormat walletRupiah = NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp ',
  decimalDigits: 0,
);

typedef WalletCreditUsage = ({
  String used,
  String available,
  double? utilization,
});

String walletTypeLabel(WalletType? type) => switch (type) {
  WalletType.cash => tr('Cash'),
  WalletType.bank => tr('Bank account'),
  WalletType.ewallet => tr('E-wallet'),
  WalletType.savings => tr('Savings'),
  WalletType.investment => tr('Investment'),
  WalletType.creditCard => tr('Credit card'),
  WalletType.other || null => tr('Wallet'),
};

/// The wallet card from the old confirmation step.
/// [WalletCard.all] is the "all wallets" total card.
class WalletCard extends StatelessWidget {
  final WalletType? type; // null = all wallets
  final Color color;
  final String name;
  final String? issuer;
  final int value;
  final int walletCount; // only used by the all-wallets card
  final int? incomeToday; // null = hide the today row
  final int? expenseToday;
  final Color? gradientTint;
  final String? formattedBalance;
  final WalletCreditUsage? creditUsage;
  final String? creditLabel;
  final bool isEmergency;
  final bool balanceHidden;
  final VoidCallback? onToggleBalance;
  final Widget? balanceAction;
  final double? minHeight;
  final bool _inDeck;

  const WalletCard({
    super.key,
    this.isEmergency = false,
    required WalletType this.type,
    required this.color,
    required this.name,
    required this.value,
    this.issuer,
    this.incomeToday = 0,
    this.expenseToday = 0,
    this.gradientTint,
    this.formattedBalance,
  }) : walletCount = 0,
       creditUsage = null,
       creditLabel = null,
       balanceHidden = false,
       onToggleBalance = null,
       balanceAction = null,
       minHeight = null,
       _inDeck = false;

  const WalletCard.deck({
    super.key,
    this.isEmergency = false,
    required WalletType this.type,
    required this.color,
    required this.name,
    required this.value,
    this.formattedBalance,
    this.creditUsage,
    this.creditLabel,
    this.balanceHidden = false,
    this.onToggleBalance,
    this.balanceAction,
    this.minHeight = WalletCardSurface.activityHeight,
  }) : walletCount = 0,
       issuer = null,
       incomeToday = null,
       expenseToday = null,
       gradientTint = color,
       _inDeck = true;

  const WalletCard.all({
    super.key,
    required this.color,
    required this.value,
    required this.walletCount,
    this.incomeToday,
    this.expenseToday,
  }) : type = null,
       isEmergency = false,
       name = 'All wallets',
       issuer = null,
       gradientTint = null,
       formattedBalance = null,
       creditUsage = null,
       creditLabel = null,
       balanceHidden = false,
       onToggleBalance = null,
       balanceAction = null,
       minHeight = null,
       _inDeck = false;

  @override
  Widget build(BuildContext context) {
    final isAll = type == null;
    final typeLabel = walletTypeLabel(type);
    if (_inDeck) return _deckCard(context, typeLabel);
    final ink = context.colors.onSurface;
    return WalletCardSurface(
      tint: gradientTint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isAll ? context.tr('Total balance') : name,
                  style: context.text.titleMedium?.copyWith(color: ink),
                ),
              ),
              _TypeBadge(type: type, indicatorColor: isAll ? null : color),
            ],
          ),
          FittedBox(
            alignment: AlignmentDirectional.centerStart,
            fit: BoxFit.scaleDown,
            child: MoneyText(
              formattedBalance ?? walletRupiah.format(value),
              style: context.text.displayMedium?.copyWith(
                color: ink,
                fontFeatures: AppTypography.tabularFigures,
              ),
            ),
          ),
          Text(
            isAll
                ? '$walletCount ${walletCount == 1 ? context.tr("wallet") : context.tr("wallets")}'
                : [typeLabel, ?issuer].join(' / '),
            style: context.text.bodyMedium?.copyWith(color: ink),
          ),
          if (incomeToday != null || expenseToday != null) ...[
            const SizedBox(height: AppDimensions.space16),
            Divider(height: 1, color: ink.withValues(alpha: 0.18)),
            const SizedBox(height: AppDimensions.space16),
            Row(
              children: [
                if (incomeToday != null)
                  _TodayCell(
                    icon: PhosphorIconsBold.arrowDownLeft,
                    label: context.tr('Income today'),
                    value: incomeToday!,
                    fg: ink,
                  ),
                if (expenseToday != null)
                  _TodayCell(
                    icon: PhosphorIconsBold.arrowUpRight,
                    label: context.tr('Expense today'),
                    value: expenseToday!,
                    fg: ink,
                    alignEnd: true,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _deckCard(BuildContext context, String typeLabel) {
    final isCredit = type == WalletType.creditCard;
    final ink = context.colors.onSurface;
    final labelStyle = context.text.labelSmall?.copyWith(color: ink);
    final balance = isCredit
        ? creditUsage?.available ?? '—'
        : formattedBalance ?? walletRupiah.format(value);

    return WalletCardSurface(
      tint: gradientTint,
      minHeight: minHeight,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: AppDimensions.space8,
            children: [
              _TypeBadge(type: type, indicatorColor: color),
              Expanded(
                flex: isCredit ? 1 : 2,
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall?.copyWith(color: ink),
                ),
              ),
              Expanded(
                child: Text(
                  isCredit
                      ? creditLabel ?? context.tr('Credit')
                      : isEmergency
                      ? context.tr('Emergency fund')
                      : typeLabel,
                  textAlign: TextAlign.end,
                  style: labelStyle,
                ),
              ),
            ],
          ),
          if (isCredit)
            _creditUtilization(context)
          else
            const SizedBox(height: AppDimensions.space8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isCredit)
                      Text(context.tr('Left credit'), style: labelStyle),
                    FittedBox(
                      alignment: AlignmentDirectional.centerStart,
                      fit: BoxFit.scaleDown,
                      child: MoneyText(
                        balanceHidden ? '••••••' : balance,
                        semanticsLabel: balanceHidden
                            ? (isCredit
                                  ? context.tr('Available credit hidden')
                                  : context.tr('Balance hidden'))
                            : null,
                        maxLines: 1,
                        style: context.text.displaySmall?.copyWith(
                          color: ink,
                          fontFeatures: AppTypography.tabularFigures,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (balanceAction case final action?)
                action
              else if (onToggleBalance != null)
                _balanceToggle(ink),
            ],
          ),
        ],
      ),
    );
  }

  Widget _balanceToggle(Color color) => IconButton(
    tooltip: balanceHidden ? tr('Show balance') : tr('Hide balance'),
    onPressed: onToggleBalance,
    icon: Icon(
      balanceHidden ? PhosphorIconsRegular.eyeSlash : PhosphorIconsRegular.eye,
      size: AppDimensions.iconSize,
      color: color,
    ),
  );

  Widget _creditUtilization(BuildContext context) {
    final colors = context.colors;
    final usage = creditUsage;
    final utilization = usage?.utilization;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppDimensions.space4,
      children: [
        Row(
          spacing: AppDimensions.space8,
          children: [
            Expanded(
              child: FittedBox(
                alignment: AlignmentDirectional.centerStart,
                fit: BoxFit.scaleDown,
                child: Text.rich(
                  TextSpan(
                    text: context.tr('Used '),
                    children: [
                      moneySpan(
                        context,
                        balanceHidden ? '••••••' : usage?.used ?? '—',
                      ),
                    ],
                  ),
                  semanticsLabel: balanceHidden
                      ? context.tr('Used credit hidden')
                      : null,
                  style: context.text.labelMedium?.copyWith(
                    color: colors.onSurface,
                    fontFeatures: AppTypography.tabularFigures,
                  ),
                ),
              ),
            ),
            if (!balanceHidden && utilization != null)
              Text(
                context.tr('{0}% used', [(utilization * 100).round()]),
                style: context.text.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
          ],
        ),
        if (utilization != null)
          ExcludeSemantics(
            child: LinearProgressIndicator(
              value: balanceHidden ? 0 : utilization.clamp(0.0, 1.0),
              minHeight: AppDimensions.space8,
              borderRadius: AppDimensions.controlRadius,
              color: context.extra.primaryAction,
              backgroundColor: colors.outlineVariant,
              trackGap: 0,
              stopIndicatorRadius: 0,
            ),
          ),
      ],
    );
  }
}

class WalletCardSurface extends StatelessWidget {
  const WalletCardSurface({
    super.key,
    this.tint,
    this.minHeight,
    this.gradient,
    required this.child,
  });

  static const activityHeight = AppDimensions.space8 * 30;
  static const carouselMinHeight = AppDimensions.space8 * 26;

  final Color? tint;
  final double? minHeight;
  final Gradient? gradient;
  final Widget child;

  Color _readableTint(Color surface, Color tint, double opacity, Color ink) {
    final inkLuminance = ink.computeLuminance() + 0.05;
    bool isReadable(Color background) {
      final luminance = background.computeLuminance() + 0.05;
      return math.max(luminance, inkLuminance) /
              math.min(luminance, inkLuminance) >=
          4.5;
    }

    final background = Color.lerp(surface, tint, opacity)!;
    if (isReadable(background)) return background;

    var readable = 0.0;
    var tooStrong = opacity;
    for (var i = 0; i < 8; i++) {
      final amount = (readable + tooStrong) / 2;
      if (isReadable(Color.lerp(surface, tint, amount)!)) {
        readable = amount;
      } else {
        tooStrong = amount;
      }
    }
    return Color.lerp(surface, tint, readable)!;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final surface = colors.surface;
    final dark = colors.brightness == Brightness.dark;
    final tint = this.tint;
    final height = minHeight;
    final glass = context.theme.extension<GlassStyle>();
    final constraints = height == null
        ? null
        : BoxConstraints(minHeight: height);
    if (glass != null) {
      final tintColor = _readableTint(
        surface,
        tint ?? colors.primary,
        dark ? 0.32 : 0.48,
        colors.onSurfaceVariant,
      );
      return GlassPanel(
        style: glass,
        shape: const RoundedRectangleBorder(
          borderRadius: AppDimensions.cardRadius,
        ),
        gradient:
            gradient ??
            LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                tintColor.withAlpha(190),
                glass.panel.colors.first,
                glass.panel.colors.last,
              ],
            ),
        child: Container(
          width: double.infinity,
          constraints: constraints,
          padding: const EdgeInsets.all(AppDimensions.space16),
          child: child,
        ),
      );
    }
    return Container(
      width: double.infinity,
      constraints: constraints,
      padding: const EdgeInsets.all(AppDimensions.space16),
      foregroundDecoration: BoxDecoration(
        borderRadius: AppDimensions.cardRadius,
        border: Border.fromBorderSide(AppSurface.edge(colors)),
      ),
      decoration: BoxDecoration(
        borderRadius: AppDimensions.cardRadius,
        boxShadow: AppSurface.shadows(colors),
        gradient:
            gradient ??
            LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                tint == null
                    ? colors.primaryContainer
                    : _readableTint(
                        surface,
                        tint,
                        dark ? 0.12 : 0.34,
                        colors.onSurfaceVariant,
                      ),
                tint == null
                    ? surface
                    : _readableTint(
                        surface,
                        tint,
                        dark ? 0.03 : 0.08,
                        colors.onSurfaceVariant,
                      ),
              ],
            ),
      ),
      child: child,
    );
  }
}

class _TodayCell extends StatelessWidget {
  final IconData icon;
  final String label;
  final int value;
  final Color fg;
  final bool alignEnd;

  const _TodayCell({
    required this.icon,
    required this.label,
    required this.value,
    required this.fg,
    this.alignEnd = false,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Row(
        mainAxisAlignment: alignEnd
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: fg.withValues(alpha: 0.15),
            ),
            child: Icon(icon, size: AppDimensions.iconSize, color: fg),
          ),
          const SizedBox(width: AppDimensions.space8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: context.text.labelSmall?.copyWith(color: fg),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: CountUpText(
                    value: value,
                    style: context.text.titleSmall?.copyWith(
                      color: fg,
                      fontFeatures: AppTypography.tabularFigures,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TypeBadge extends StatelessWidget {
  final WalletType? type;
  final Color? indicatorColor;

  const _TypeBadge({required this.type, this.indicatorColor});

  @override
  Widget build(BuildContext context) {
    final badge = WalletIcon(type: type, size: 40);
    if (indicatorColor == null) return badge;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        badge,
        PositionedDirectional(
          bottom: 0,
          end: 0,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: indicatorColor,
              shape: BoxShape.circle,
              border: Border.all(color: context.colors.surface, width: 2),
            ),
            child: const SizedBox.square(dimension: 12),
          ),
        ),
      ],
    );
  }
}
