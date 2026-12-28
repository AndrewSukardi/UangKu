import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/widgets/action_footer.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/picker_sheet_layout.dart';
import 'package:UangKu/widgets/wallet_picker_row.dart';

class BudgetWalletPickerField extends StatelessWidget {
  const BudgetWalletPickerField({
    super.key,
    required this.wallets,
    this.combine = false,
    required this.selectedIds,
    required this.valueLabel,
    required this.onSelected,
  });

  final List<Wallet> wallets;
  final bool combine;
  final Set<int> selectedIds;
  final String valueLabel;
  final ValueChanged<Set<int>> onSelected;

  Future<void> _open(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final options = wallets
        .where(
          (wallet) => !wallet.isArchived || selectedIds.contains(wallet.id),
        )
        .toList();
    final draft = Set<int>.of(selectedIds);
    var query = '';
    final picked = await showPickerSheet<Set<int>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          final currency = options
              .where((wallet) => draft.contains(wallet.id))
              .firstOrNull
              ?.currency;
          final visible = options
              .where(
                (wallet) =>
                    (combine ||
                        currency == null ||
                        wallet.currency == currency) &&
                    wallet.name.toLowerCase().contains(query),
              )
              .toList();
          return SearchablePickerSheet(
            title: context.tr('Choose wallets'),
            showSearch: options.isNotEmpty,
            searchHint: context.tr('Search wallets'),
            onSearchChanged: (text) =>
                setState(() => query = text.trim().toLowerCase()),
            results: visible.isEmpty
                ? PickerEmptyState(
                    options.isEmpty
                        ? context.tr('No wallets available')
                        : context.tr('No results'),
                  )
                : PickerChoiceList(
                    hasFooter: true,
                    itemCount: visible.length,
                    itemBuilder: (context, index) {
                      final wallet = visible[index];
                      final selected = draft.contains(wallet.id);
                      return WalletPickerRow(
                        key: ValueKey(wallet.id),
                        type: wallet.type,
                        name: wallet.name,
                        detail: wallet.currency,
                        selected: selected,
                        multiSelect: true,
                        onTap: () => setState(() {
                          if (selected) {
                            draft.remove(wallet.id);
                          } else {
                            draft.add(wallet.id);
                          }
                        }),
                      );
                    },
                  ),
            footer: PickerApplyFooter(
              onApply: draft.isEmpty
                  ? null
                  : () => Navigator.pop(context, draft),
            ),
          );
        },
      ),
    );
    if (context.mounted && picked != null) onSelected(picked);
  }

  @override
  Widget build(BuildContext context) => FormPickerField(
    label: context.tr('Wallets'),
    isRequired: true,
    value: valueLabel,
    leading: const Icon(PhosphorIconsRegular.wallet),
    onPressed: () => _open(context),
  );
}
