import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:skeletonizer/skeletonizer.dart';

import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/features/form_data/wallet_form_data.dart';
import 'package:UangKu/features/page/bank.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/picker_sheet_header.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/picker_sheet_layout.dart';
import 'package:UangKu/widgets/wallet_icon.dart';

typedef BanksFor =
    Stream<List<BankWithIcon>> Function({
      String? search,
      WalletType? forWalletType,
    });

const double _bankTileGap = AppDimensions.space8;
const EdgeInsets _bankTilePadding = EdgeInsets.all(AppDimensions.space8);

WalletType _providerIconType(WalletType walletType) =>
    walletType == WalletType.ewallet ? WalletType.ewallet : WalletType.bank;

// ── the field on the form ────────────────────────────────────────────

class BankPickerField extends StatelessWidget {
  final WalletFormData formData;
  final BanksFor banksFor;

  const BankPickerField({
    super.key,
    required this.formData,
    required this.banksFor,
  });

  String get _emptyTitle =>
      formData.isEWallet ? tr('Choose an e-wallet') : tr('Choose a bank');

  Future<void> _open(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showPickerSheet<Bank>(
      context: context,
      builder: (_) => BankPickerSheet(
        walletType: formData.type,
        banksFor: banksFor,
        selectedId: formData.selectedBank.value?.id,
      ),
    );
    if (context.mounted && picked != null) formData.selectBank(picked);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Bank?>(
      valueListenable: formData.selectedBank,
      builder: (context, bank, _) {
        return FormPickerField(
          label: formData.bankLabel,
          isRequired: true,
          value: bank?.name ?? _emptyTitle,
          leading: WalletSymbol(type: _providerIconType(formData.type)),
          onPressed: () => _open(context),
        );
      },
    );
  }
}

// ── the bottom sheet ─────────────────────────────────────────────────

class BankPickerSheet extends StatefulWidget {
  final WalletType walletType;
  final BanksFor banksFor;
  final int? selectedId;

  const BankPickerSheet({
    super.key,
    required this.walletType,
    required this.banksFor,
    required this.selectedId,
  });

  @override
  State<BankPickerSheet> createState() => _BankPickerSheetState();
}

class _BankPickerSheetState extends State<BankPickerSheet> {
  late Stream<List<BankWithIcon>> _stream;
  String _query = '';
  bool get _isEWallet => widget.walletType == WalletType.ewallet;

  Future<void> _addProvider() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final bank = await AddBankPage.open(context, isEWallet: _isEWallet);
    if (mounted && bank != null) Navigator.pop(context, bank);
  }

  @override
  void initState() {
    super.initState();
    _stream = _load('');
  }

  Stream<List<BankWithIcon>> _load(String q) =>
      widget.banksFor(search: q, forWalletType: widget.walletType);

  /// Only a new search creates a new stream (not every rebuild).
  void _onSearch(String q) => setState(() {
    _query = q;
    _stream = _load(q);
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<BankWithIcon>>(
      stream: _stream,
      builder: (context, snap) {
        final banks = snap.data ?? const <BankWithIcon>[];
        // No banks at all (not just "no search results"): small sheet, no search.
        final noData = snap.hasData && banks.isEmpty && _query.trim().isEmpty;
        return SearchablePickerSheet(
          title: _isEWallet
              ? context.tr('Choose an e-wallet')
              : context.tr('Choose a bank'),
          trailing: PickerSheetAddButton(
            tooltip: _isEWallet
                ? context.tr('Add e-wallet')
                : context.tr('Add bank'),
            onPressed: _addProvider,
          ),
          showSearch: !noData,
          searchHint: context.tr('Search banks or e-wallets'),
          onSearchChanged: _onSearch,
          results: !snap.hasData
              ? const _BankListSkeleton()
              : banks.isEmpty
              ? PickerEmptyState(
                  noData
                      ? context.tr('No banks yet')
                      : context.tr('No results'),
                )
              : PickerChoiceList(
                  itemCount: banks.length,
                  itemBuilder: (context, i) {
                    final bank = banks[i].bank;
                    return PickerChoiceRow(
                      key: ValueKey(bank.id),
                      leading: WalletSymbol(
                        type: _providerIconType(widget.walletType),
                      ),
                      title: Text(bank.name),
                      detail:
                          bank.shortName != null && bank.shortName != bank.name
                          ? Text(bank.shortName!)
                          : null,
                      selected: bank.id == widget.selectedId,
                      onTap: () => Navigator.pop(context, bank),
                    );
                  },
                ),
        );
      },
    );
  }
}

/// Placeholder rows shown by Skeletonizer while the banks load.
class _BankListSkeleton extends StatelessWidget {
  const _BankListSkeleton();

  @override
  Widget build(BuildContext context) {
    return Skeletonizer(
      enabled: true,
      effect: SolidColorEffect(color: context.colors.outlineVariant),
      ignoreContainers: true,
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: AppDimensions.formHorizontalPadding.copyWith(
          top: AppDimensions.space8,
          bottom: AppDimensions.space24,
        ),
        itemCount: 8,
        separatorBuilder: (_, _) =>
            const SizedBox(height: AppDimensions.space8),
        itemBuilder: (context, _) => Padding(
          padding: _bankTilePadding,
          child: Row(
            children: [
              const SizedBox.square(
                dimension: AppDimensions.touchTarget,
                child: Center(
                  child: Bone.square(size: AppDimensions.touchTarget / 2),
                ),
              ),
              const SizedBox(width: _bankTileGap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      context.tr('Bank Placeholder'),
                      style: context.text.bodyLarge,
                    ),
                    Text(context.tr('Short'), style: context.text.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
