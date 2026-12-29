import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/exchange_rates.dart';
import 'package:UangKu/features/form_data/transaction_form_data.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/money_text.dart';

class TransferRateField extends StatefulWidget {
  const TransferRateField({
    super.key,
    required this.form,
    required this.destination,
    required this.walletName,
    required this.saved,
  });

  final TransactionFormData form;
  final Currency destination;
  final String walletName;
  final ManualRate? saved;

  @override
  State<TransferRateField> createState() => _TransferRateFieldState();
}

class _TransferRateFieldState extends State<TransferRateField> {
  final _card = GlobalKey();
  TransactionFormData get form => widget.form;

  void _openPad() {
    final pad = form.exchangeRatePad;
    pad.open(field: _card);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && pad.isOpen) pad.ensureFieldVisible();
    });
  }

  Widget _header(BuildContext context, {required bool separateActions}) {
    final colors = context.colors;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppDimensions.space8,
      children: [
        Text.rich(
          TextSpan(
            text: context.tr('Exchange rate'),
            children: [
              TextSpan(
                text: ' *',
                style: TextStyle(color: context.extra.error.foreground),
              ),
            ],
          ),
          style: context.text.labelMedium,
        ),
        if (widget.saved case final saved?)
          TextButton.icon(
            onPressed: () => form.useSavedRate(saved),
            style: TextButton.styleFrom(
              backgroundColor: colors.primaryContainer,
              foregroundColor: colors.onPrimaryContainer,
              textStyle: context.text.labelSmall,
              minimumSize: const Size(0, AppDimensions.space32),
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimensions.space8,
              ),
            ).copyWith(backgroundBuilder: context.glass?.buttonLayer()),
            icon: const Icon(
              PhosphorIconsRegular.checkCircle,
              size: AppDimensions.space16,
            ),
            label: Text(
              context.tr('Saved · {0}', [
                (form.rateReversed ? saved.inverse : saved).compact,
              ]),
            ),
          ),
        if (separateActions)
          Row(mainAxisSize: MainAxisSize.min, children: _actions(context)),
      ],
    );
  }

  List<Widget> _actions(BuildContext context) => [
    IconButton(
      tooltip: context.tr('Flip exchange rate'),
      onPressed: form.flipRate,
      icon: CircleAvatar(
        radius: AppDimensions.space16,
        backgroundColor: context.controlColor,
        foregroundColor: context.extra.primaryAction,
        child: const Icon(
          PhosphorIconsRegular.arrowsLeftRight,
          size: AppDimensions.space16,
        ),
      ),
    ),
    IconButton(
      tooltip: context.tr('Open exchange rate keypad'),
      onPressed: _openPad,
      icon: Icon(
        PhosphorIconsRegular.keyboard,
        color: context.colors.onSurfaceVariant,
        size: AppDimensions.iconSize,
      ),
    ),
  ];

  Widget _input(BuildContext context, {required bool separateActions}) {
    final colors = context.colors;
    final unitStyle = context.text.labelSmall?.copyWith(
      color: colors.onSurface,
    );
    return TextFormField(
      controller: form.exchangeRate,
      readOnly: true,
      showCursor: false,
      enableInteractiveSelection: false,
      keyboardType: TextInputType.none,
      onTap: _openPad,
      style: context.text.titleSmall?.copyWith(
        fontFeatures: AppTypography.tabularFigures,
      ),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: (value) {
        if (value == null || value.isEmpty) {
          return context.tr('Exchange rate is required');
        }
        if (form.amount.value > 0 && form.convertedAmount == null) {
          return context.tr('Enter a rate that gives a valid received amount');
        }
        return null;
      },
      decoration: InputDecoration(
        constraints: const BoxConstraints(minHeight: AppDimensions.touchTarget),
        filled: true,
        fillColor: colors.surfaceContainer,
        enabledBorder: OutlineInputBorder(
          borderRadius: AppDimensions.controlRadius,
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        contentPadding: EdgeInsets.zero,
        hintText: '0',
        errorMaxLines: 3,
        prefixIcon: Padding(
          padding: const EdgeInsets.only(
            left: AppDimensions.space16,
            right: AppDimensions.space8,
          ),
          child: Center(
            widthFactor: 1,
            child: Text('1 ${form.rateBase} =', style: unitStyle),
          ),
        ),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.only(
                left: AppDimensions.space4,
                right: separateActions ? AppDimensions.space16 : 0,
              ),
              child: Text(form.rateTarget!, style: unitStyle),
            ),
            if (!separateActions) ..._actions(context),
          ],
        ),
      ),
    );
  }

  Widget _preview(BuildContext context, int received) {
    final unit = widget.destination;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppDimensions.space8,
      children: [
        Text(
          context.tr('{0} receives', [widget.walletName]),
          style: context.text.bodyMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        MoneyText(
          '≈ ${unit.symbol}${formatMinorAmount(received, unit.minorUnit)}',
          symbol: unit.symbol,
          style: context.text.labelMedium?.copyWith(
            color: context.colors.onPrimaryContainer,
            fontWeight: FontWeight.w600,
            fontFeatures: AppTypography.tabularFigures,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final received = form.convertedAmount;
    final pad = form.exchangeRatePad;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TapRegion(
          groupId: pad,
          onTapUpOutside: (_) {
            if (pad.isOpen) pad.done();
          },
          child: FormFieldSurface(
            key: _card,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.space16,
                AppDimensions.space8,
                AppDimensions.space16,
                AppDimensions.space8 + AppDimensions.space4,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Leave room for the two currency codes and a decimal quote.
                  final separateActions =
                      constraints.maxWidth <
                      2 * AppDimensions.touchTarget +
                          10 * MediaQuery.textScalerOf(context).scale(16);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _header(context, separateActions: separateActions),
                      if (widget.saved == null)
                        const SizedBox(height: AppDimensions.space8),
                      _input(context, separateActions: separateActions),
                      if (received != null) ...[
                        const SizedBox(height: AppDimensions.space8),
                        _preview(context, received),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        if (received != null && !form.usingSavedRate)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              widget.saved == null
                  ? context.tr('Save exchange rate')
                  : context.tr('Update saved rate'),
            ),
            subtitle: Text(context.tr('Excludes transfer fees')),
            value: form.rememberRate,
            onChanged: (value) =>
                setState(() => form.rememberRate = value ?? false),
          ),
      ],
    );
  }
}
