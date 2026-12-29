import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/picker_sheet_header.dart';
import 'package:UangKu/widgets/picker_sheet_layout.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/wallet_icon.dart';
import 'package:UangKu/widgets/wallet_picker_row.dart';

const int _addWalletResult = -1;

String? _balanceLabel(WalletBalance wallet, Currency? currency, bool showDue) {
  if (currency == null && wallet.currency != 'IDR') return null;
  final isCredit = wallet.type == WalletType.creditCard;
  final due = showDue && wallet.statementDate != null;
  final amount = formatMoney(
    due
        ? wallet.paymentDueMinor
        : isCredit
        ? wallet.usedCreditMinor
        : wallet.balanceMinor,
    currency?.minorUnit ?? 0,
    currency?.symbol ?? 'Rp',
  );
  if (due) return tr('Due {0}', [amount]);
  if (wallet.isEmergency) return tr('Emergency fund · {0}', [amount]);
  return isCredit ? tr('Used {0}', [amount]) : amount;
}

class WalletPickerField extends StatelessWidget {
  final String label;
  final List<WalletBalance> wallets; // already filtered by the caller
  final Map<String, Currency> currencies;
  final int? selectedId;
  final ValueChanged<WalletBalance> onSelected;
  final VoidCallback? onAddWallet;
  final VoidCallback? onRemove;
  final String? helper;
  final bool showStatementDue;

  const WalletPickerField({
    super.key,
    required this.label,
    required this.wallets,
    required this.selectedId,
    required this.onSelected,
    this.currencies = const {},
    this.onAddWallet,
    this.onRemove,
    this.helper,
    this.showStatementDue = false,
  });

  WalletBalance? get _selected {
    for (final w in wallets) {
      if (w.walletId == selectedId) return w;
    }
    return null;
  }

  Future<void> _open(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showPickerSheet<int>(
      context: context,
      builder: (_) => _WalletPickerSheet(
        wallets: wallets,
        currencies: currencies,
        selectedId: selectedId,
        canAdd: onAddWallet != null,
        showStatementDue: showStatementDue,
      ),
    );
    if (picked == null) return;
    if (picked == _addWalletResult) {
      onAddWallet?.call();
      return;
    }
    for (final w in wallets) {
      if (w.walletId == picked) {
        onSelected(w);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormPickerField(
          label: label,
          isRequired: onRemove == null,
          onClose: onRemove,
          value: selected?.name ?? context.tr('Select a wallet'),
          leading: selected == null
              ? const Icon(
                  PhosphorIconsBold.wallet,
                  size: AppDimensions.iconSize,
                )
              : WalletSymbol(type: selected.type),
          onPressed: () => _open(context),
        ),
        if (helper != null) Text(helper!, style: context.text.bodySmall),
      ],
    );
  }
}

// ── bottom sheet ──────────────────────────────────────────────────────

class _WalletPickerSheet extends StatefulWidget {
  final List<WalletBalance> wallets;
  final Map<String, Currency> currencies;
  final int? selectedId;
  final bool canAdd;
  final bool showStatementDue;

  const _WalletPickerSheet({
    required this.wallets,
    required this.currencies,
    required this.selectedId,
    required this.canAdd,
    required this.showStatementDue,
  });

  @override
  State<_WalletPickerSheet> createState() => _WalletPickerSheetState();
}

class _WalletPickerSheetState extends State<_WalletPickerSheet> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasData = widget.wallets.isNotEmpty;
    final q = _search.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.wallets
        : widget.wallets
              .where((w) => w.name.toLowerCase().contains(q))
              .toList();

    return SearchablePickerSheet(
      title: context.tr('Choose a wallet'),
      trailing: widget.canAdd
          ? PickerSheetAddButton(
              tooltip: context.tr('Add wallet'),
              onPressed: () => Navigator.pop(context, _addWalletResult),
            )
          : null,
      showSearch: hasData,
      searchController: _search,
      searchHint: context.tr('Search wallets'),
      onSearchChanged: (_) => setState(() {}),
      results: filtered.isEmpty
          ? PickerEmptyState(
              hasData ? context.tr('No results') : context.tr('No wallets yet'),
            )
          : PickerChoiceList(
              itemCount: filtered.length,
              itemBuilder: (context, index) {
                final wallet = filtered[index];
                return WalletPickerRow(
                  key: ValueKey(wallet.walletId),
                  type: wallet.type,
                  name: wallet.name,
                  detail: _balanceLabel(
                    wallet,
                    widget.currencies[wallet.currency],
                    widget.showStatementDue,
                  ),
                  selected: wallet.walletId == widget.selectedId,
                  onTap: () => Navigator.pop(context, wallet.walletId),
                );
              },
            ),
    );
  }
}
