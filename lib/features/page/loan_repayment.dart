import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/features/wallet/wallet_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/daos/plans_dao.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/form_page_scaffold.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/utils/format_minor_amount.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/number_pad.dart';
import 'package:UangKu/widgets/wallet_picker_field.dart';
import 'package:UangKu/widgets/optional_action.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

class LoanRepaymentPage extends ConsumerStatefulWidget {
  const LoanRepaymentPage._(this.plans, this.currencies, this.settleAll);

  final List<PlanSummary> plans;
  final Map<String, Currency> currencies;
  final bool settleAll;

  static Future<bool?> open(
    BuildContext context,
    List<PlanSummary> plans,
    Map<String, Currency> currencies, {
    bool settleAll = false,
  }) => Navigator.of(context, rootNavigator: true).push<bool>(
    AppRoute.slideUp<bool>(LoanRepaymentPage._(plans, currencies, settleAll)),
  );

  @override
  ConsumerState<LoanRepaymentPage> createState() => _LoanRepaymentPageState();
}

class _LoanRepaymentPageState extends ConsumerState<LoanRepaymentPage> {
  final _walletIds = <String, int>{};
  final _visibleWallets = <String>{};
  final _date = ValueNotifier<DateTime?>(DateTime.now());
  late final _single = widget.settleAll ? null : widget.plans.single;
  late final _currency = widget.currencies[_single?.plan.currency];
  late final _amount = TextEditingController(
    text: _single == null
        ? ''
        : formatMinorAmount(
            _single.remainingMinor,
            _currency!.minorUnit,
            grouping: false,
          ),
  );
  late final _pad = _single == null
      ? null
      : DecimalAmountPadController(
          _amount,
          () => _currency!.minorUnit,
          maxDigits: 19,
        );
  late final _changes = Listenable.merge([_pad, _date]);

  @override
  void dispose() {
    _pad?.dispose();
    _amount.dispose();
    _date.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wallets =
        ref.watch(walletBalancesProvider).value ?? const <WalletBalance>[];
    final kind = widget.plans.first.plan.kind;
    final debt = kind == PlanKind.debt;
    final single = _single;
    final pad = _pad;
    final totals = <String, int>{};
    for (final loan in widget.plans) {
      final code = loan.plan.currency;
      totals[code] = (totals[code] ?? 0) + loan.remainingMinor;
    }
    final codes = totals.keys.toList()..sort();
    final choices = {
      for (final code in codes)
        code: wallets
            .where((w) => w.currency == code && w.type != WalletType.creditCard)
            .toList(),
    };
    final selected = <String, int>{};
    for (final code in codes) {
      final available = choices[code]!;
      final id = _walletIds[code];
      if (available.any((wallet) => wallet.walletId == id)) {
        selected[code] = id!;
      }
    }

    int? amountMinor() {
      final text = _amount.text;
      final digits = text.endsWith(',')
          ? text.substring(0, text.length - 1)
          : text;
      return parseMinorAmount(digits, _currency!.minorUnit);
    }

    String money(String code, int minor) {
      final currency = widget.currencies[code]!;
      return '${currency.symbol} ${formatMinorAmount(minor, currency.minorUnit)}';
    }

    final title = debt
        ? (widget.settleAll
              ? context.tr('Pay all debts')
              : context.tr('Pay back debt'))
        : (widget.settleAll
              ? context.tr('Collect all repayments')
              : context.tr('Collect repayment'));
    return FormPageScaffold<bool>(
      title: title,
      saveLabel: debt
          ? context.tr('Record payment')
          : context.tr('Record collection'),
      listenable: _changes,
      keyboardBuilder: pad == null
          ? null
          : (context) => NumberPad.docked(
              context,
              pad,
              zeroShortcut: _currency?.zeroShortcut,
            ),
      isValid: () {
        if (_date.value == null || selected.length != _walletIds.length) {
          return false;
        }
        if (single == null) return true;
        final amount = amountMinor();
        return amount != null && amount > 0 && amount <= single.remainingMinor;
      },
      guardSave: (save) => runWalletAction(
        context,
        ref.read(appDatabaseProvider),
        selected.values.toSet(),
        save,
      ),
      onSave: () async {
        pad?.done();
        await ref
            .read(plansDaoProvider)
            .recordLoanRepayments(
              kind: kind,
              amounts: single == null
                  ? {
                      for (final loan in widget.plans)
                        loan.plan.id: loan.remainingMinor,
                    }
                  : {single.plan.id: amountMinor()!},
              walletIds: selected,
              occurredAt: _date.value!,
              settleAll: widget.settleAll,
            );
        return true;
      },
      optionalActions: _visibleWallets.length == codes.length
          ? null
          : OptionalAction(
              label: 'wallet',
              icon: PhosphorIconsBold.wallet,
              onPressed: () => setState(() => _visibleWallets.addAll(codes)),
            ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppDimensions.space16,
        children: [
          if (single != null) ...[
            Text(
              single.plan.counterparty?.trim().isNotEmpty == true
                  ? single.plan.counterparty!.trim()
                  : single.plan.name,
              style: context.text.titleMedium,
            ),
            AppField.number(
              key: const ValueKey('repayment-amount'),
              label: context.tr('Amount ({0})', [single.plan.currency]),
              amountPad: pad,
              prefixText: '${_currency!.symbol} ',
              isRequired: true,
              helper: context.tr('{0} outstanding', [
                money(single.plan.currency, single.remainingMinor),
              ]),
              validator: (_) {
                final value = amountMinor();
                if (value == null || value <= 0) {
                  return context.tr('Enter a positive amount');
                }
                if (value > single.remainingMinor) {
                  return context.tr('Amount exceeds the outstanding balance');
                }
                return null;
              },
            ),
          ] else
            Text(
              debt
                  ? context.tr('Record a payment for every outstanding debt.')
                  : context.tr(
                      'Record a collection for every outstanding receivable.',
                    ),
              style: context.text.bodyMedium,
            ),
          if (widget.settleAll)
            for (final code in codes)
              MoneyText(
                '$code · ${money(code, totals[code]!)}',
                symbol: widget.currencies[code]!.symbol,
                style: context.text.titleMedium,
              ),
          AppField.date(
            label: context.tr('Date'),
            date: _date,
            isRequired: true,
          ),
          for (final code in codes)
            if (_visibleWallets.contains(code))
              WalletPickerField(
                key: ValueKey(code),
                label: codes.length == 1
                    ? context.tr('Wallet')
                    : context.tr('{0} wallet', [code]),
                wallets: choices[code]!,
                currencies: widget.currencies,
                selectedId: selected[code],
                onSelected: (wallet) =>
                    setState(() => _walletIds[code] = wallet.walletId),
                onRemove: () => setState(() {
                  _visibleWallets.remove(code);
                  _walletIds.remove(code);
                }),
              ),
        ].staggered(dy: 0),
      ),
    );
  }
}
