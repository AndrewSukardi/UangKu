import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/chart/chart_transactions.dart';
import 'package:UangKu/features/form_data/read_models.dart';
import 'package:UangKu/features/wallet/transaction_preview_dialog.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/detail_dialog.dart';

/// A plan's opening entries and its subsequent payments have separate pages.
class PlanDetailsDialog extends ConsumerStatefulWidget {
  const PlanDetailsDialog({
    super.key,
    required this.plan,
    required this.remaining,
    this.installmentDetails,
  });

  final PaymentPlan plan;
  final String remaining;
  // Card purchases are stored as plans without an opening ledger entry.
  final Widget? installmentDetails;

  Future<void> show(BuildContext context) => showDialog<void>(
    context: context,
    animationStyle: AppMotion.sheet(context),
    builder: (_) => this,
  );

  @override
  ConsumerState<PlanDetailsDialog> createState() => _PlanDetailsDialogState();
}

class _PlanDetailsDialogState extends ConsumerState<PlanDetailsDialog> {
  final _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _select(int index) {
    final duration = AppMotion.transitionFor(context);
    if (duration == Duration.zero) {
      _pages.jumpToPage(index);
    } else {
      _pages.animateToPage(
        index,
        duration: duration,
        curve: Curves.easeOutCubic,
      );
    }
  }

  Widget _dot(int index, String label) {
    final selected = index == _page;
    return Semantics(
      button: true,
      selected: selected,
      label: tr('{0}, page {1} of 2', [label, index + 1]),
      child: InkWell(
        onTap: () => _select(index),
        borderRadius: AppDimensions.controlRadius,
        child: SizedBox.square(
          dimension: AppDimensions.touchTarget,
          child: Align(
            alignment: index == 0
                ? AlignmentDirectional.centerEnd
                : AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimensions.space4,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected
                      ? context.extra.primaryAction
                      : context.colors.outlineVariant,
                ),
                child: const SizedBox.square(dimension: AppDimensions.space8),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final installment = plan.kind == PlanKind.cardInstallment;
    final feed = ref.watch(planTransactionsProvider(plan.id));
    final currencies = {
      for (final unit
          in ref.watch(currenciesProvider).value ?? const <Currency>[])
        unit.code: unit,
    };
    final entries = feed.value ?? const <TransactionDetails<Wallet?>>[];
    final openings = entries.where((e) => e.tx.planPaymentId == null).toList();
    final payments = entries.where((e) => e.tx.planPaymentId != null).toList();
    final status = feed.hasError
        ? context.tr('Could not load transactions.')
        : !feed.hasValue
        ? context.tr('Loading transactions…')
        : null;
    final details =
        widget.installmentDetails ??
        ListView.separated(
          key: const PageStorageKey('openings'),
          padding: AppDimensions.dialogHorizontalPadding,
          itemCount: openings.isEmpty ? 1 : openings.length,
          separatorBuilder: (_, _) =>
              const Divider(height: AppDimensions.space32),
          itemBuilder: (context, index) {
            if (openings.isEmpty) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppDimensions.space8,
                children: [
                  Text(plan.name, style: context.text.titleMedium),
                  DetailRow(
                    label: context.tr('Outstanding balance'),
                    value: widget.remaining,
                    isMoney: true,
                  ),
                  Text(
                    status ?? context.tr('No opening transaction recorded.'),
                  ),
                ],
              );
            }
            final entry = openings[index];
            return TransactionDetailsContent(
              entry: entry,
              title: entry.historyTitle,
              currencies: currencies,
            );
          },
        );
    final history = CustomScrollView(
      key: const PageStorageKey('payments'),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: AppDimensions.dialogHorizontalPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppDimensions.space8,
              children: [
                Text(
                  plan.counterparty ?? plan.name,
                  style: context.text.titleMedium,
                ),
                DetailRow(
                  label: installment
                      ? context.tr('Remaining installments')
                      : context.tr('Outstanding balance'),
                  value: widget.remaining,
                  isMoney: true,
                ),
                if (status != null)
                  Text(status)
                else if (payments.isEmpty)
                  Text(switch (plan.kind) {
                    PlanKind.cardInstallment => context.tr(
                      'No installments posted yet.',
                    ),
                    PlanKind.receivable => context.tr('No collections yet.'),
                    PlanKind.debt => context.tr('No payments yet.'),
                  })
                else if (installment)
                  Text(context.tr('Installments posted to this card')),
              ],
            ),
          ),
        ),
        if (payments.isNotEmpty)
          ChartTransactions(
            entries: payments,
            currencies: currencies,
            walletId: installment ? plan.walletId : null,
          ),
        const SliverToBoxAdapter(
          child: SizedBox(height: AppDimensions.space16),
        ),
      ],
    );

    final titles = [
      context.tr('Transaction details'),
      context.tr('Payment history'),
    ];
    return Dialog(
      insetPadding: const EdgeInsets.all(AppDimensions.space16),
      constraints: const BoxConstraints(
        maxWidth: 360,
        maxHeight: AppDimensions.controlHeight * 10,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: AppDimensions.dialogHorizontalPadding.copyWith(
              top: AppDimensions.space16,
              bottom: AppDimensions.space8,
            ),
            child: Semantics(
              header: true,
              liveRegion: true,
              child: Text(titles[_page], style: context.text.titleMedium),
            ),
          ),
          Expanded(
            child: PageView(
              controller: _pages,
              onPageChanged: (page) => setState(() => _page = page),
              children: [details, history],
            ),
          ),
          Padding(
            padding: AppDimensions.dialogFooterPadding,
            child: Row(
              children: [
                const Spacer(),
                _dot(0, titles[0]),
                _dot(1, titles[1]),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      style: AppTheme.dismissAction(context),
                      onPressed: () => Navigator.pop(context),
                      child: Text(context.tr('Done')),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
