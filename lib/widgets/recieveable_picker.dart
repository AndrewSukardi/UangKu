import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/picker_sheet_layout.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/pressable.dart';

String _money(ReceivableRow row, int minor) =>
    '${row.symbol} ${formatMinorAmount(minor, row.minorUnit)}';

class ReceivablePickerField extends StatelessWidget {
  final IconData icon;
  final List<ReceivableRow> items;
  final int? selectedId;
  final ValueChanged<ReceivableRow?> onSelected;
  final Color accent; // green for income
  final int payAmount;
  final String label;
  final String emptyTitle;
  final String emptyHint;
  final String emptyListText;

  const ReceivablePickerField({
    super.key,
    required this.icon,
    required this.items,
    required this.selectedId,
    required this.onSelected,
    required this.accent,
    this.payAmount = 0,
    this.label = 'REPAYMENT FOR',
    this.emptyTitle = 'Not a repayment',
    this.emptyHint = 'Tap to pick who is paying you back',
    this.emptyListText = 'No open receivables',
  });

  ReceivableRow? get _selected {
    for (final r in items) {
      if (r.planId == selectedId) return r;
    }
    return null;
  }

  Future<void> _open(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showPickerSheet<ReceivableRow>(
      context: context,
      builder: (_) => _ReceivableSheet(
        icon: icon,
        items: items,
        selectedId: selectedId,
        accent: accent,
        emptyListText: tr(emptyListText),
      ),
    );
    if (context.mounted && picked != null) onSelected(picked);
  }

  @override
  Widget build(BuildContext context) {
    final gray = context.colors.onSurfaceVariant;
    final selected = _selected;
    final has = selected != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FormFieldHeader(label: context.tr(label), isRequired: true),
        Pressable(
          pressedScale: 0.98,
          onTap: () => _open(context),
          child: FormFieldSurface(
            child: Container(
              constraints: const BoxConstraints(minHeight: 68),
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimensions.space16,
                vertical: AppDimensions.space8,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          has ? selected.counterparty : context.tr(emptyTitle),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: has ? context.colors.onSurface : gray,
                          ),
                        ),
                        const SizedBox(height: AppDimensions.space8),
                        MoneyText(
                          has
                              ? context.tr('{0} left', [
                                  _money(selected, selected.leftMinor),
                                ])
                              : context.tr(emptyHint),
                          symbol: selected?.symbol ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall?.copyWith(color: gray),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppDimensions.space8),
                  if (has)
                    InkResponse(
                      onTap: () => onSelected(null),
                      radius: 20,
                      child: Padding(
                        padding: const EdgeInsets.all(AppDimensions.space8),
                        child: Icon(
                          PhosphorIconsBold.x,
                          size: AppDimensions.iconSize,
                          color: gray,
                        ),
                      ),
                    )
                  else
                    Icon(PhosphorIconsBold.caretRight, color: gray),
                ],
              ),
            ),
          ),
        ),
        if (has) ...[
          const SizedBox(height: AppDimensions.space8),
          Builder(
            builder: (context) {
              final over = payAmount > selected.leftMinor;
              final after = (selected.leftMinor - payAmount).clamp(
                0,
                selected.leftMinor,
              );
              return MoneyText(
                over
                    ? context.tr('More than the {0} still owed', [
                        _money(selected, selected.leftMinor),
                      ])
                    : after == 0
                    ? context.tr('Owed {0}, fully paid', [
                        _money(selected, selected.leftMinor),
                      ])
                    : context.tr('Owed {0}, {1} left after this', [
                        _money(selected, selected.leftMinor),
                        _money(selected, after),
                      ]),
                symbol: selected.symbol,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodySmall?.copyWith(
                  color: over ? context.extra.error.foreground : gray,
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

class _ReceivableSheet extends StatefulWidget {
  final IconData icon;
  final List<ReceivableRow> items;
  final int? selectedId;
  final Color accent;
  final String emptyListText;

  const _ReceivableSheet({
    required this.icon,
    required this.items,
    required this.selectedId,
    required this.accent,
    required this.emptyListText,
  });

  @override
  State<_ReceivableSheet> createState() => _ReceivableSheetState();
}

class _ReceivableSheetState extends State<_ReceivableSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final hasData = widget.items.isNotEmpty;
    final q = _query.trim().toLowerCase();
    final list = widget.items
        .where((r) => q.isEmpty || r.counterparty.toLowerCase().contains(q))
        .toList();

    return SearchablePickerSheet(
      title: context.tr('Choose a repayment'),
      showSearch: hasData,
      searchHint: context.tr('Search repayments'),
      onSearchChanged: (v) => setState(() => _query = v),
      results: list.isEmpty
          ? PickerEmptyState(
              hasData ? context.tr('No results') : widget.emptyListText,
            )
          : PickerChoiceList(
              itemCount: list.length,
              itemBuilder: (context, index) {
                final item = list[index];
                return PickerChoiceRow(
                  key: ValueKey(item.planId),
                  leading: Icon(widget.icon),
                  title: Text(item.counterparty),
                  detail: MoneyText(
                    context.tr('{0} left of {1}', [
                      _money(item, item.leftMinor),
                      _money(item, item.principalMinor),
                    ]),
                    symbol: item.symbol,
                    style: context.text.bodySmall?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  accent: widget.accent,
                  selected: item.planId == widget.selectedId,
                  onTap: () => Navigator.pop(context, item),
                );
              },
            ),
    );
  }
}
