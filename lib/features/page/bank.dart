import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/form_data/wallet_form_data.dart';
import 'package:UangKu/features/form_page_scaffold.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/color_picker_field.dart';
import 'package:UangKu/widgets/form_type_tabs.dart';
import 'package:UangKu/widgets/optional_action.dart';
import 'package:UangKu/widgets/reveal.dart';

class AddBankPage extends ConsumerStatefulWidget {
  const AddBankPage({super.key, required this.isEWallet});

  final bool isEWallet;

  static Future<Bank?> open(BuildContext context, {required bool isEWallet}) =>
      Navigator.of(
        context,
      ).push<Bank>(AppRoute.slideUp<Bank>(AddBankPage(isEWallet: isEWallet)));

  @override
  ConsumerState<AddBankPage> createState() => _AddBankPageState();
}

class _AddBankPageState extends ConsumerState<AddBankPage> {
  static const _maxNameLength = 80;

  final _name = TextEditingController();
  final _shortName = TextEditingController();
  late BankType _type = widget.isEWallet ? BankType.ewallet : BankType.bank;
  bool _showShortName = false;
  String? _color;

  bool get _canSave =>
      _name.text.trim().isNotEmpty && (widget.isEWallet || _color != null);

  @override
  void dispose() {
    _name.dispose();
    _shortName.dispose();
    super.dispose();
  }

  Future<Bank> _save() {
    if (!_canSave) {
      throw StateError(tr('Complete the required provider fields.'));
    }

    final name = _name.text.trim();
    final shortName = _shortName.text.trim();
    final type = _type;
    final color = _color;
    final dao = ref.read(banksDaoProvider);
    return dao.transaction(() async {
      final id = await dao.addCustomBank(
        name: name,
        shortName: shortName.isEmpty ? null : shortName,
        type: type,
        color: color,
      );
      return (await dao.getBank(id))!;
    });
  }

  void _removeShortName() {
    _shortName.clear();
    setState(() => _showShortName = false);
  }

  @override
  Widget build(BuildContext context) {
    final isEWallet = widget.isEWallet;
    final defaultColor = walletDefaultColorHex(
      isEWallet ? WalletType.ewallet : WalletType.bank,
      null,
    );
    return FormPageScaffold<Bank>(
      title: isEWallet ? context.tr('Add e-wallet') : context.tr('Add bank'),
      saveLabel: isEWallet
          ? context.tr('Save e-wallet')
          : context.tr('Save bank'),
      backHeader: true,
      listenable: _name,
      isValid: () => _canSave,
      onSave: _save,
      optionalActions: _showShortName
          ? null
          : OptionalAction(
              label: context.tr('short name'),
              icon: PhosphorIconsBold.tag,
              onPressed: () => setState(() => _showShortName = true),
            ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!isEWallet) ...[
            FormTypeTabs<BankType>(
              labels: {
                BankType.bank: context.tr('Bank'),
                BankType.digitalBank: context.tr('Digital bank'),
              },
              selected: _type,
              onSelected: (type) => setState(() => _type = type),
            ),
            const SizedBox(height: AppDimensions.space16),
          ],
          AppField.text(
            label: isEWallet
                ? context.tr('E-wallet name')
                : context.tr('Bank name'),
            hint: context.tr('e.g. {0}', [
              isEWallet ? 'GoPay' : 'Bank Central Asia',
            ]),
            isRequired: true,
            controller: _name,
            maxLength: _maxNameLength,
            textCapitalization: TextCapitalization.words,
          ),
          const SizedBox(height: AppDimensions.space16),
          ColorPickerField(
            label: context.tr('Brand color'),
            isRequired: !isEWallet,
            defaultHex: defaultColor,
            selectedHex: _color,
            onChanged: (color) => setState(() {
              _color = isEWallet ? color : color ?? defaultColor;
            }),
          ),
          Collapse(
            visible: _showShortName,
            padding: const EdgeInsets.only(top: AppDimensions.space16),
            scrollIntoViewOnShow: true,
            builder: (_) => AppField.text(
              label: context.tr('Short name'),
              hint: context.tr('e.g. {0}', [isEWallet ? 'GoPay' : 'BCA']),
              controller: _shortName,
              maxLength: _maxNameLength,
              textInputAction: TextInputAction.done,
              suffixIcon: IconButton(
                tooltip: context.tr('Remove short name'),
                icon: const Icon(
                  PhosphorIconsBold.x,
                  size: AppDimensions.iconSize,
                ),
                onPressed: _removeShortName,
              ),
            ),
          ),
        ].staggered(dy: 0),
      ),
    );
  }
}
