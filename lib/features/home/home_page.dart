import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/features/settings/currency_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/home_providers.dart';
import 'package:UangKu/core/providers/local_day.dart';
import 'package:UangKu/features/page/wallet.dart';
import 'package:UangKu/features/wallet/wallet_loading.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/app_snack_bar.dart';
import 'package:UangKu/widgets/main_header.dart';
import 'package:UangKu/widgets/reveal.dart';

import 'home_activity.dart';
import 'home_balance.dart';
import 'home_insights.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: const MainHeader(),
    body: AppSnackBarHost(
      child: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: AppDimensions.formHorizontalPadding.copyWith(
            top: AppDimensions.space8,
            bottom: AppDimensions.bottomNavigationClearance,
          ),
          child: _overview(context, ref),
        ),
      ),
    ),
  );

  Widget _overview(BuildContext context, WidgetRef ref) {
    final units = ref.watch(currenciesProvider);
    final balances = ref.watch(walletBalancesProvider);
    if (units.hasError || balances.hasError) {
      return Text(context.tr('Could not load your wallets.'));
    }
    if (!balances.hasValue || !units.hasValue) {
      return const WalletCardSkeleton();
    }
    final currencies = {for (final unit in units.requireValue) unit.code: unit};
    final preferred = ref.watch(settingProvider(defaultCurrencyKey)) ?? 'IDR';
    final currency = currencies[preferred];
    if (currency == null) return Text(context.tr('Currency unavailable.'));
    final wallets = balances.requireValue.where(
      (w) => w.type != WalletType.creditCard,
    );
    final quotes = ref.watch(rateBookProvider);
    if (quotes.isLoading && !quotes.hasValue) {
      return const WalletCardSkeleton();
    }
    final rates = quotes.value;
    final amounts = <String, BigInt>{};
    for (final w in wallets) {
      amounts[w.currency] =
          (amounts[w.currency] ?? BigInt.zero) + BigInt.from(w.balanceMinor);
    }
    final missing = <String>{};
    var total = amounts[preferred] ?? BigInt.zero;
    if (rates != null) {
      for (final entry in amounts.entries) {
        if (entry.key == preferred) continue;
        final value = rates.balance(entry.value, entry.key, preferred);
        if (value == null) {
          missing.add(entry.key);
        } else {
          total += value;
        }
      }
      if (missing.isNotEmpty) total = amounts[preferred] ?? BigInt.zero;
    }
    final month = ref.watch(homeMonthProvider(preferred));
    final today = ref.watch(localDayProvider);
    final needsRates = {...missing, ...?month.value?.missingRates};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppDimensions.space16,
      children: [
        if (wallets.isEmpty)
          RaisedSurface(
            child: Padding(
              padding: const EdgeInsets.all(AppDimensions.space16),
              child: Column(
                spacing: AppDimensions.space8,
                children: [
                  Text(context.tr('Add a wallet to see your balance here.')),
                  FilledButton(
                    onPressed: () => WalletPage.open(context),
                    child: Text(context.tr('Add wallet')),
                  ),
                ],
              ),
            ),
          )
        else
          HomeBalance(
            total: total,
            breakdown: {
              for (final e in amounts.entries) ?currencies[e.key]: e.value,
            },
            estimated:
                rates != null &&
                missing.isEmpty &&
                amounts.keys.any((key) => key != preferred),
            incomplete: missing.isNotEmpty,
            currency: currency,
            month: month.value,
            today: today,
            canTransfer: balances.requireValue.length >= 2,
          ),
        if (quotes.hasError)
          Text(
            context.tr('Could not load rates. Showing {0} only.', [preferred]),
          ),
        if (needsRates.isNotEmpty)
          MissingRates(codes: needsRates, master: preferred),
        if (month.hasError)
          Text(context.tr('Could not load this month’s activity.'))
        else if (month.value case final data?) ...[
          FinancialHealth(flow: data.flow, currency: currency),
          SpendingHighlights(
            combined: rates != null && data.missingRates.isEmpty,
            spending: data.spending,
            total: data.flow.expenseMinor,
            currency: currency,
            today: today,
          ),
        ],
        UpcomingPayments(currencies: currencies, today: today),
        LatestLoans(receivables: true, currencies: currencies),
        LatestLoans(receivables: false, currencies: currencies),
        RecentActivity(currencies: currencies, today: today),
      ].staggered(),
    );
  }
}
