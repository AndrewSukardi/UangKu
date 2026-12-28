import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/l10n/display_names.dart';
import 'package:UangKu/features/settings/currency_page.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/form_page_scaffold.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/category_picker_field.dart';
import 'package:UangKu/widgets/filter_pill.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/form_type_tabs.dart';
import 'package:UangKu/widgets/number_input_box.dart';
import 'package:UangKu/widgets/number_pad.dart';
import 'package:UangKu/widgets/optional_action.dart';
import 'package:UangKu/widgets/reveal.dart';

import 'budget_wallet_picker_field.dart';

enum _BudgetScope { wallet, category }

class BudgetPage extends ConsumerStatefulWidget {
  const BudgetPage({
    super.key,
    this.category,
    this.budgetId,
    this.initialCurrency,
  });

  static Future<void> open(
    BuildContext context, {
    CategoryWithIcon? category,
    int? budgetId,
    String? initialCurrency,
  }) => Navigator.of(context).push(
    AppRoute.slideUp<void>(
      BudgetPage(
        category: category,
        budgetId: budgetId,
        initialCurrency: initialCurrency,
      ),
    ),
  );

  final CategoryWithIcon? category;
  final int? budgetId;
  final String? initialCurrency;

  @override
  ConsumerState<BudgetPage> createState() => _BudgetPageState();
}

class _BudgetPageState extends ConsumerState<BudgetPage> {
  late final _existing = switch (widget.budgetId) {
    final id? => ref.read(budgetsDaoProvider).getBudgetWithWallets(id),
    null => null,
  };

  @override
  Widget build(BuildContext context) {
    final currencies = ref.watch(currenciesProvider);
    final walletData = ref.watch(
      walletsWithIconProvider(const WalletFilter(includeArchived: true)),
    );
    if (walletData.hasError) {
      return _BudgetLoadingPage(error: context.tr('Could not load wallets'));
    }
    if (!walletData.hasValue) return const _BudgetLoadingPage();
    final wallets = walletData.requireValue.map((item) => item.wallet).toList();

    return currencies.when(
      loading: () => const _BudgetLoadingPage(),
      error: (_, _) =>
          _BudgetLoadingPage(error: context.tr('Could not load currencies')),
      data: (list) {
        if (_existing == null) {
          final base = ref.watch(settingProvider(defaultCurrencyKey)) ?? 'IDR';
          final preferred = widget.initialCurrency ?? base;
          final activeWallets = wallets
              .where((wallet) => !wallet.isArchived)
              .toList();
          final matching = activeWallets
              .where((wallet) => wallet.currency == preferred)
              .toList();
          final wallet = matching.firstOrNull ?? activeWallets.firstOrNull;
          if (wallet == null) {
            return _BudgetLoadingPage(
              error: context.tr('Add or restore a wallet to set a budget.'),
            );
          }
          final foreign = activeWallets.map((w) => w.currency).toSet()
            ..remove(base);
          final rates = ref.watch(rateBookProvider);
          if (foreign.isNotEmpty && rates.isLoading && !rates.hasValue) {
            return const _BudgetLoadingPage();
          }
          return _BudgetForm(
            defaultCombined:
                widget.initialCurrency == null &&
                foreign.isNotEmpty &&
                foreign.every((code) => rates.value?.rate(code, base) != null),
            currencies: list,
            wallets: wallets,
            initialCurrency: wallet.currency,
            initialWalletIds: {
              if (widget.initialCurrency == null
                  ? activeWallets.length == 1
                  : matching.length == 1)
                wallet.id,
            },
            initialCategory: widget.category,
          );
        }
        return FutureBuilder(
          future: _existing,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const _BudgetLoadingPage();
            }
            final existing = snapshot.data;
            if (existing == null) {
              return _BudgetLoadingPage(
                error: context.tr('Could not load this budget'),
              );
            }
            return _BudgetForm(
              currencies: list,
              wallets: wallets,
              initialCurrency: existing.budget.currency,
              initialWalletIds: existing.walletIds?.toSet(),
              initialCategory: widget.category,
              existing: existing.budget,
            );
          },
        );
      },
    );
  }
}

class _BudgetLoadingPage extends StatelessWidget {
  const _BudgetLoadingPage({this.error});
  final String? error;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('Budget'))),
    body: Center(
      child: error == null ? const CircularProgressIndicator() : Text(error!),
    ),
  );
}

class _BudgetForm extends ConsumerStatefulWidget {
  const _BudgetForm({
    this.defaultCombined = false,
    required this.currencies,
    required this.wallets,
    required this.initialCurrency,
    required this.initialWalletIds,
    this.initialCategory,
    this.existing,
  });

  final List<Currency> currencies;
  final bool defaultCombined;
  final List<Wallet> wallets;
  final String initialCurrency;
  final Set<int>? initialWalletIds;
  final CategoryWithIcon? initialCategory;
  final Budget? existing;

  @override
  ConsumerState<_BudgetForm> createState() => _BudgetFormState();
}

class _LimitDraft {
  _LimitDraft(this.currency, {int initialAmount = 0, this.walletIds})
    : amount = ValueNotifier(initialAmount);

  final Currency currency;
  final ValueNotifier<int> amount;
  final fieldKey = GlobalKey();
  late final pad = MinorAmountPadController(
    amount,
    () => currency.minorUnit,
    maxDigits: 15,
  );
  Set<int>? walletIds;

  void dispose() {
    pad.dispose();
    amount.dispose();
  }
}

class _BudgetFormState extends ConsumerState<_BudgetForm> {
  // Keep drafts when toggling currencies so the user can undo a deselection.
  final _drafts = <String, _LimitDraft>{};
  late final _codes = {widget.initialCurrency};
  late String _walletCode = widget.initialCurrency;
  late bool _combined = widget.existing?.isCombined ?? widget.defaultCombined;
  late final String _master = widget.existing?.isCombined == true
      ? widget.initialCurrency
      : ref.read(settingProvider(defaultCurrencyKey)) ?? 'IDR';
  _LimitDraft? _combinedDraft;
  _LimitDraft get _shared => _combinedDraft ??= _LimitDraft(
    widget.currencies.firstWhere((c) => c.code == _master),
    initialAmount: widget.existing?.isCombined == true
        ? widget.existing!.amountMinor
        : 0,
    walletIds: widget.existing?.isCombined == true
        ? widget.initialWalletIds
        : null,
  );
  bool get _byCategory => _scope == _BudgetScope.category;

  late BudgetPeriod _period = widget.existing?.period ?? BudgetPeriod.monthly;
  late int? _categoryId = widget.existing == null
      ? widget.initialCategory?.category.id
      : widget.existing!.categoryId;
  late _BudgetScope _scope = _categoryId == null
      ? _BudgetScope.wallet
      : _BudgetScope.category;
  late CategoryWithIcon? _selectedCategory = widget.initialCategory;
  late final _name = TextEditingController(text: widget.existing?.name);
  late bool _showName = widget.existing != null;

  _LimitDraft _draft(String code) => _drafts.putIfAbsent(code, () {
    final initial =
        code == widget.initialCurrency && widget.existing?.isCombined != true;
    return _LimitDraft(
      widget.currencies.firstWhere((c) => c.code == code),
      initialAmount: initial ? widget.existing?.amountMinor ?? 0 : 0,
      walletIds: initial ? widget.initialWalletIds : null,
    );
  });

  Set<int>? _selection(_LimitDraft limit) {
    // A new category limit starts with every wallet of its currency.
    if (!_combined &&
        _byCategory &&
        widget.existing == null &&
        limit.walletIds?.isEmpty == true) {
      return null;
    }
    return limit.walletIds;
  }

  bool _valid(_LimitDraft limit) {
    if (limit.amount.value <= 0) return false;
    final ids = _selection(limit);
    if (ids == null) return true;
    return ids.isNotEmpty &&
        widget.wallets
                .where(
                  (wallet) =>
                      (_combined || wallet.currency == limit.currency.code) &&
                      ids.contains(wallet.id),
                )
                .length ==
            ids.length;
  }

  @override
  void dispose() {
    for (final limit in _drafts.values) {
      limit.dispose();
    }
    _combinedDraft?.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _save(String suggestedName, List<_LimitDraft> limits) async {
    final dao = ref.read(budgetsDaoProvider);
    final customName = _name.text.trim();
    final name = customName.isEmpty ? suggestedName : customName;
    final categoryId = _byCategory ? _categoryId : null;
    final period = _period;
    final combined = _combined;
    final existing = widget.existing;
    final rows = [
      for (final limit in limits)
        (
          currency: limit.currency.code,
          amount: limit.amount.value,
          wallets: _selection(limit),
        ),
    ];
    // Editing keeps the original row in its currency unless explicitly replaced.
    final editedCode = rows.any((r) => r.currency == existing?.currency)
        ? existing?.currency
        : rows.first.currency;
    await dao.transaction(() async {
      for (final row in rows) {
        if (existing != null && row.currency == editedCode) {
          await dao.updateBudget(
            existing.id,
            BudgetsCompanion(
              name: Value(name),
              isCombined: Value(combined),
              currency: Value(row.currency),
              amountMinor: Value(row.amount),
              period: Value(period),
              categoryId: Value(categoryId),
              walletId: row.wallets == null
                  ? const Value(null)
                  : const Value.absent(),
            ),
            walletIds: row.wallets,
          );
        } else {
          await dao.addBudget(
            name: name,
            isCombined: combined,
            currency: row.currency,
            amountMinor: row.amount,
            period: period,
            categoryId: categoryId,
            walletIds: row.wallets,
            startDay: existing?.startDay ?? 1,
            alertPercent: existing?.alertPercent ?? 80,
          );
        }
      }
    });
  }

  Widget _limitFields(_LimitDraft limit) {
    final currency = limit.currency;
    final ids = _selection(limit);
    final options = !_combined && _byCategory
        ? widget.wallets.where((w) => w.currency == currency.code).toList()
        : widget.wallets;
    final selected = options
        .where(
          (w) =>
              ids?.contains(w.id) ??
              ((_combined || w.currency == currency.code) && !w.isArchived),
        )
        .toList();
    final label = switch (selected) {
      _ when _combined && ids == null => tr('All wallets'),
      _ when ids == null => tr('All {0} wallets', [currency.code]),
      [] => tr('Select wallets'),
      [final wallet] => wallet.name,
      _ when _combined => tr('{0} wallets', [selected.length]),
      _ => tr('{0} wallets · {1}', [selected.length, currency.code]),
    };
    final hasCurrency = ids?.isEmpty != true;
    return Column(
      key: ValueKey(currency.code),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NumberInputBox(
          fieldKey: limit.fieldKey,
          label: tr('Spending limit'),
          controller: limit.pad,
          currencyCode: hasCurrency ? currency.code : null,
          prefixText: hasCurrency ? currency.symbol : '',
        ),
        const SizedBox(height: AppDimensions.space8),
        if (!_byCategory) ...[
          Text(
            tr('All expenses in the selected wallets'),
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppDimensions.space8),
        ],
        BudgetWalletPickerField(
          wallets: options,
          combine: _combined,
          selectedIds: {for (final w in selected) w.id},
          valueLabel: label,
          onSelected: (selection) => setState(() {
            if (_combined) {
              limit.walletIds =
                  options.every((w) => w.isArchived || selection.contains(w.id))
                  ? null
                  : selection;
              return;
            }
            final code = options
                .firstWhere((w) => selection.contains(w.id))
                .currency;
            if (!_byCategory) {
              // An amount entered before choosing any wallet has no currency yet.
              if (ids?.isEmpty == true && !_drafts.containsKey(code)) {
                final target = _draft(code);
                target.amount.value = rescaleMinorAmount(
                  limit.amount.value,
                  currency.minorUnit,
                  target.currency.minorUnit,
                  999999999999999,
                );
              }
              _walletCode = code;
              if (_codes.length == 1) {
                _codes
                  ..clear()
                  ..add(code);
              }
            }
            final all =
                _byCategory &&
                options.every((w) => w.isArchived || selection.contains(w.id));
            _draft(code).walletIds = all ? null : selection;
          }),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider(CategoryType.expense));
    final items = [...?categories.value];
    final selected = _selectedCategory;
    if (selected != null &&
        selected.category.id == _categoryId &&
        !items.any((item) => item.category.id == selected.category.id)) {
      items.add(selected);
    }
    final categoryName = items
        .where((item) => item.category.id == _categoryId)
        .firstOrNull
        ?.category
        .displayName;
    final suggestedName = _byCategory
        ? categoryName ?? context.tr('Category budget')
        : context.tr('All expenses');
    final codes = _byCategory ? _codes : {_walletCode};
    if (codes.any((code) => !widget.currencies.any((c) => c.code == code))) {
      return _BudgetLoadingPage(error: context.tr('No currencies available'));
    }
    final limits = _combined ? [_shared] : codes.map(_draft).toList();
    final rates = ref.watch(rateBookProvider).value;
    final showMode =
        widget.existing?.isCombined == true ||
        widget.wallets.any(
          (w) => !w.isArchived && rates?.rate(w.currency, _master) != null,
        );
    final missing = {
      if (_combined && rates != null)
        for (final wallet in widget.wallets)
          if ((_shared.walletIds?.contains(wallet.id) ?? !wallet.isArchived) &&
              wallet.currency != _master &&
              rates.rate(wallet.currency, _master) == null)
            wallet.currency,
    };
    final available = {
      for (final wallet in widget.wallets)
        if (!wallet.isArchived) wallet.currency,
      widget.initialCurrency,
    };
    final periodLabels = {
      BudgetPeriod.weekly: context.tr('Weekly'),
      BudgetPeriod.monthly: context.tr('Monthly'),
      BudgetPeriod.yearly: context.tr('Yearly'),
    };

    return FormPageScaffold<void>(
      title: widget.existing == null
          ? context.tr('Set new budget')
          : context.tr('Edit budget'),
      backHeader: true,
      saveLabel: context.tr('Save budget'),
      listenable: Listenable.merge([
        _name,
        for (final limit in limits) limit.pad,
      ]),
      isValid: () =>
          (!_combined || rates != null) &&
          missing.isEmpty &&
          (!_byCategory || _categoryId != null) &&
          limits.every(_valid),
      onSave: () => _save(suggestedName, limits),
      header: FormTypeTabs(
        appearance: FormTypeTabsAppearance.pill,
        labels: {
          _BudgetScope.wallet: context.tr('Wallet'),
          _BudgetScope.category: context.tr('Category'),
        },
        selected: _scope,
        onSelected: (scope) => setState(() => _scope = scope),
      ),
      keyboardBuilder: (context) {
        final active = limits.where((limit) => limit.pad.isOpen).firstOrNull;
        if (active == null) return null;
        return NumberPad.docked(
          context,
          active.pad,
          zeroShortcut: active.currency.zeroShortcut,
        );
      },
      optionalActions: _showName
          ? null
          : OptionalAction(
              label: context.tr('budget name'),
              icon: PhosphorIconsBold.notePencil,
              onPressed: () => setState(() => _showName = true),
            ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_byCategory) ...[
            CategoryPickerField(
              type: CategoryType.expense,
              isRequired: true,
              items: items,
              selectedId: _categoryId,
              allowBudget: false,
              onSelected: (item) => setState(() {
                _categoryId = item?.category.id;
                _selectedCategory = item;
              }),
            ),
            const SizedBox(height: AppDimensions.space16),
          ],
          if (showMode) ...[
            FormFieldHeader(
              label: context.tr('Budget calculation'),
              isRequired: true,
            ),
            FormTypeTabs<bool>(
              labels: {
                true: context.tr('Combined'),
                false: context.tr('Per currency'),
              },
              selected: _combined,
              onSelected: (value) => setState(() => _combined = value),
            ),
            const SizedBox(height: AppDimensions.space16),
          ],
          if (_combined) ...[
            Text(
              context.tr(
                'One {0} limit across wallets using your saved rates.',
                [_master],
              ),
              style: context.text.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppDimensions.space8),
            if (missing.isNotEmpty) ...[
              MissingRates(codes: missing, master: _master),
              const SizedBox(height: AppDimensions.space8),
            ],
          ] else if (_byCategory) ...[
            if (available.length > 1) ...[
              FormFieldHeader(
                label: context.tr('Currency limits'),
                isRequired: true,
              ),
              Wrap(
                spacing: AppDimensions.space8,
                children: [
                  for (final code in available)
                    FilterPill(
                      label: code,
                      selected: _codes.contains(code),
                      onPressed: () => setState(() {
                        if (!_codes.add(code) && _codes.length > 1) {
                          _codes.remove(code);
                        }
                        if (!_codes.contains(_walletCode)) {
                          _walletCode = _codes.first;
                        }
                      }),
                    ),
                ],
              ),
              Text(
                context.tr('Each selected currency gets its own budget.'),
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppDimensions.space16),
            ],
          ],
          for (final limit in limits) ...[
            _limitFields(limit),
            const SizedBox(height: AppDimensions.space16),
          ],
          FormFieldHeader(label: context.tr('Budget period'), isRequired: true),
          FormTypeTabs(
            appearance: FormTypeTabsAppearance.pill,
            labels: periodLabels,
            selected: _period,
            onSelected: (period) => setState(() => _period = period),
          ),
          Collapse(
            visible: _showName,
            scrollIntoViewOnShow: true,
            padding: const EdgeInsets.only(top: AppDimensions.space16),
            builder: (_) => AppField.text(
              controller: _name,
              label: context.tr('Budget name'),
              hint: suggestedName,
              maxLength: 80,
              textCapitalization: TextCapitalization.sentences,
              onClose: () => setState(() {
                _name.clear();
                _showName = false;
              }),
            ),
          ),
        ].staggered(dy: 0),
      ),
    );
  }
}

String formatBudgetAmount(int minor, int minorUnit, {bool grouping = true}) =>
    formatMinorAmount(minor, minorUnit, grouping: grouping);
