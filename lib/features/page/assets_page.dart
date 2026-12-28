import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/features/wallet/wallet_guard.dart';
import 'package:UangKu/l10n/display_names.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/form_page_scaffold.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/add_icon_button.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/category_icon.dart';
import 'package:UangKu/widgets/category_picker_field.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/number_pad.dart';
import 'package:UangKu/widgets/option_picker_field.dart';
import 'package:UangKu/widgets/wallet_icon.dart';

class AssetsPage extends ConsumerWidget {
  const AssetsPage({super.key});

  static Future<void> openForm(
    BuildContext context, {
    required Map<String, Currency> currencies,
    required Currency currency,
    AssetPurchaseItem? item,
  }) => Navigator.of(context, rootNavigator: true).push(
    AppRoute.slideUp<void>(
      _AssetPurchaseForm(
        currencies: currencies.values.toList(),
        initialCurrency: currency,
        purchase: item?.purchase,
        source: item?.wallet,
      ),
    ),
  );

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    AssetPurchase purchase,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.sheet(context),
      builder: (context) => AlertDialog(
        title: Text(context.tr('Delete purchase?')),
        content: Text(
          purchase.transactionId == null
              ? purchase.name
              : context.tr(
                  'Deleting “{0}” will also remove the expense and restore the wallet balance.',
                  [purchase.name],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('Cancel')),
          ),
          FilledButton(
            style: AppTheme.destructiveConfirmation(context),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Delete')),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(assetPurchasesDaoProvider).deletePurchase(purchase.id);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Could not delete the purchase.'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final purchases = ref.watch(assetPurchasesProvider);
    final categories = ref.watch(categoriesProvider(CategoryType.asset));
    final categoryById = {
      for (final item in categories.value ?? const <CategoryWithIcon>[])
        item.category.id: item,
    };
    final currencies = ref.watch(currenciesProvider);
    final units = {
      for (final currency in currencies.value ?? const <Currency>[])
        currency.code: currency,
    };
    final preferred = ref.watch(settingProvider(defaultCurrencyKey)) ?? 'IDR';
    final defaultCurrency = units[preferred] ?? units.values.firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Assets')),
        titleTextStyle: context.pageTitleStyle,
        centerTitle: true,
        actionsPadding: const EdgeInsetsDirectional.only(
          end: AppDimensions.space8,
        ),
        actions: [
          AddIconButton(
            tooltip: context.tr('Add purchase'),
            onPressed: defaultCurrency == null
                ? null
                : () => openForm(
                    context,
                    currencies: units,
                    currency: defaultCurrency,
                  ),
          ),
        ],
      ),
      body: SafeArea(
        child: purchases.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) =>
              Center(child: Text(context.tr('Could not load purchases.'))),
          data: (items) {
            if (items.isEmpty) {
              return Center(
                child: Text(
                  currencies.hasError
                      ? context.tr('Could not load currencies.')
                      : context.tr('No purchases yet.'),
                ),
              );
            }
            final format = DateFormat.yMMMd(appLocaleName);
            return ListView.separated(
              padding: AppDimensions.formHorizontalPadding.copyWith(
                top: AppDimensions.space16,
                bottom: AppDimensions.space24,
              ),
              itemCount: items.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(height: AppDimensions.space8),
              itemBuilder: revealItems((context, index) {
                final item = items[index];
                final purchase = item.purchase;
                final category = categoryById[purchase.categoryId];
                final details = [
                  ?category?.category.displayName,
                  ?purchase.description,
                  ?item.wallet?.name,
                ];
                final currency = units[purchase.currency];
                final date = format.format(fromDbLocal(purchase.purchasedOn));
                final amount = currency == null
                    ? null
                    : '${currency.code} ${formatMinorAmount(purchase.amountMinor, currency.minorUnit)}';
                return FormFieldSurface(
                  key: ValueKey(purchase.id),
                  child: ListTile(
                    onTap: currency == null
                        ? null
                        : () => openForm(
                            context,
                            currencies: units,
                            currency: currency,
                            item: item,
                          ),
                    leading: category == null
                        ? null
                        : CategoryIcon(
                            item: category,
                            background: context.extra.aqua.container,
                            size: AppDimensions.touchTarget,
                          ),
                    title: Text(purchase.name),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (details.isNotEmpty)
                          Text(
                            details.join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        if (amount == null)
                          Text(date)
                        else
                          MoneyText(
                            '$amount · $date',
                            symbol: purchase.currency,
                          ),
                      ],
                    ),
                    trailing: IconButton(
                      tooltip: context.tr('Delete purchase'),
                      onPressed: () => _delete(context, ref, purchase),
                      icon: const Icon(PhosphorIconsRegular.trash),
                    ),
                  ),
                );
              }),
            );
          },
        ),
      ),
    );
  }
}

class _AssetPurchaseForm extends ConsumerStatefulWidget {
  const _AssetPurchaseForm({
    required this.currencies,
    required this.initialCurrency,
    this.purchase,
    this.source,
  });

  final List<Currency> currencies;
  final Currency initialCurrency;
  final AssetPurchase? purchase;
  final Wallet? source;

  @override
  ConsumerState<_AssetPurchaseForm> createState() => _AssetPurchaseFormState();
}

class _AssetPurchaseFormState extends ConsumerState<_AssetPurchaseForm> {
  late Currency _currency = widget.initialCurrency;
  late final _name = TextEditingController(text: widget.purchase?.name);
  late final _description = TextEditingController(
    text: widget.purchase?.description,
  );
  late int? _categoryId = widget.purchase?.categoryId;
  late int? _walletId = widget.source?.id;
  late final _date = ValueNotifier<DateTime?>(
    widget.purchase == null
        ? DateUtils.dateOnly(DateTime.now())
        : fromDbLocal(widget.purchase!.purchasedOn),
  );
  late final _price = TextEditingController(
    text: widget.purchase == null
        ? ''
        : formatMinorAmount(
            widget.purchase!.amountMinor,
            widget.initialCurrency.minorUnit,
            grouping: false,
          ),
  );
  late final _pad = DecimalAmountPadController(
    _price,
    () => _currency.minorUnit,
  );
  late final _changes = Listenable.merge([_name, _date, _pad]);

  int? get _amountMinor => parseMinorAmount(_price.text, _currency.minorUnit);

  @override
  void dispose() {
    _pad.dispose();
    _price.dispose();
    _name.dispose();
    _description.dispose();
    _date.dispose();
    super.dispose();
  }

  Future<void> _save() {
    _pad.done();
    return ref
        .read(assetPurchasesDaoProvider)
        .savePurchase(
          id: widget.purchase?.id,
          name: _name.text,
          categoryId: _categoryId,
          description: _description.text,
          walletId: _walletId,
          currency: _currency.code,
          amountMinor: _amountMinor!,
          purchasedOn: _date.value!,
        );
  }

  Widget _walletField() {
    const noWallet = 0;
    final balances = ref.watch(walletBalancesProvider);
    final wallets = (balances.value ?? const <WalletBalance>[]).where(
      (wallet) => wallet.currency == _currency.code,
    );
    final source = widget.source;
    final options = {
      noWallet: tr('No wallet'),
      ?_walletId: tr('Wallet unavailable'),
      if (source != null && source.id == _walletId) source.id: source.name,
      for (final wallet in wallets) wallet.walletId: wallet.name,
    };
    final hint = switch (_walletId) {
      null when source != null => tr(
        'Saving will remove the expense from {0} and restore its balance.',
        [source.name],
      ),
      null when balances.hasError => tr(
        'Could not load wallets. You can still save without one.',
      ),
      null when balances.hasValue && wallets.isEmpty => tr(
        'No active {0} wallets. You can save without one.',
        [_currency.code],
      ),
      null => tr('Use No wallet for gifts or purchases paid outside the app.'),
      _ when _walletId == source?.id => tr(
        'Saving updates the existing expense.',
      ),
      _ => tr('Saving records this amount as a wallet expense.'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppDimensions.space8,
      children: [
        OptionPickerField<int>(
          label: tr('Source wallet'),
          searchHint: tr('Search wallets'),
          optionLeading: (id) => id == noWallet
              ? const Icon(PhosphorIconsRegular.minusCircle)
              : WalletSymbol(
                  type: wallets
                      .where((w) => w.walletId == id)
                      .firstOrNull
                      ?.type,
                ),
          value: _walletId ?? noWallet,
          options: options,
          optionDescriptions: {
            noWallet: source == null
                ? tr('No expense or balance change')
                : tr('Remove the linked expense'),
            for (final wallet in wallets)
              wallet.walletId: formatMoney(
                wallet.balanceMinor,
                _currency.minorUnit,
                _currency.symbol,
              ),
          },
          leading: const Icon(PhosphorIconsRegular.wallet),
          onSelected: (id) =>
              setState(() => _walletId = id == noWallet ? null : id),
        ),
        Text(
          hint,
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider(CategoryType.asset));
    return FormPageScaffold<void>(
      title: widget.purchase == null
          ? context.tr('Add purchase')
          : context.tr('Edit purchase'),
      saveLabel: context.tr('Save purchase'),
      backHeader: true,
      listenable: _changes,
      isValid: () =>
          _name.text.trim().isNotEmpty &&
          _date.value != null &&
          (_amountMinor ?? 0) > 0,
      guardSave: (save) => runWalletAction(
        context,
        ref.read(appDatabaseProvider),
        {?_walletId},
        save,
      ),
      onSave: _save,
      keyboardBuilder: (context) => NumberPad.docked(
        context,
        _pad,
        zeroShortcut: _currency.zeroShortcut,
        enableCalculator: false,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppDimensions.space16,
        children: [
          AppField.text(
            key: const ValueKey('asset-purchase-name'),
            label: context.tr('Asset name'),
            controller: _name,
            isRequired: true,
            hint: context.tr('Gold bar'),
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
          ),
          CategoryPickerField(
            label: context.tr('Asset category'),
            type: CategoryType.asset,
            items: categories.value ?? const [],
            selectedId: _categoryId,
            onSelected: (item) =>
                setState(() => _categoryId = item?.category.id),
            noCategoryLabel: _categoryId == null
                ? null
                : context.tr('No category'),
            allowBudget: false,
          ),
          AppField.text(
            key: const ValueKey('asset-purchase-description'),
            label: context.tr('Description'),
            controller: _description,
            hint: context.tr('5 g, 24 karat'),
            maxLength: 500,
            minLines: 1,
            maxLines: 3,
            textInputAction: TextInputAction.done,
          ),
          AppField.date(
            key: const ValueKey('asset-purchase-date'),
            label: context.tr('Purchase date'),
            date: _date,
            isRequired: true,
          ),
          OptionPickerField(
            label: context.tr('Currency'),
            isRequired: true,
            searchHint: context.tr('Search currencies'),
            options: {
              for (final unit in widget.currencies)
                unit.code: '${unit.code} (${unit.symbol})',
            },
            value: _currency.code,
            onSelected: (code) => setState(() {
              if (code != _currency.code) _walletId = null;
              _currency = widget.currencies.firstWhere(
                (unit) => unit.code == code,
              );
            }),
          ),
          AppField.number(
            key: const ValueKey('asset-purchase-price'),
            label: _walletId == null
                ? context.tr('Purchase price or value')
                : context.tr('Purchase price'),
            amountPad: _pad,
            prefixText: '${_currency.symbol} ',
            isRequired: true,
            validator: (_) => (_amountMinor ?? 0) > 0
                ? null
                : context.tr('Enter a positive amount in {0}', [
                    _currency.code,
                  ]),
          ),
          _walletField(),
        ].staggered(dy: 0),
      ),
    );
  }
}
