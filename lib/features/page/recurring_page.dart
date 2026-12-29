import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/database/daos/transactions_dao.dart';
import 'package:UangKu/widgets/pressable.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/money_text.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/utils/format_minor_amount.dart';

final _ruleDatesProvider = StreamProvider.autoDispose(
  (ref) => ref.watch(transactionsDaoProvider).watchRuleDates(),
);

class RecurringPage extends ConsumerWidget {
  const RecurringPage({super.key});
  static Future<void> open(BuildContext c) => Navigator.of(c).push(
    MaterialPageRoute(
      builder: (_) => const PageBackdrop(child: RecurringPage()),
    ),
  );

  String _every(RecurringRule r) {
    if (r.frequency == 'custom') return tr('Custom dates');
    final unit = switch (r.frequency) {
      'daily' => tr('day'),
      'weekly' => tr('week'),
      'yearly' => tr('year'),
      _ => tr('month'),
    };
    return r.intervalCount == 1
        ? tr('Every {0}', [unit])
        : tr('Every {0} {1}s', [r.intervalCount, unit]);
  }

  ({int posted, int? total})? _progress(
    RecurringRule rule,
    List<RecurringRuleDate>? dates,
  ) {
    if (rule.frequency == RecurFreq.custom) {
      if (dates == null || dates.isEmpty) return null;
      return (
        posted: dates.where((date) => date.isPosted).length,
        total: dates.length,
      );
    }
    final next = DateTime.parse(rule.nextDueDate);
    final posted = TransactionsDao.occurrenceCount(
      rule,
      DateTime(next.year, next.month, next.day - 1),
    );
    final end = rule.endDate;
    final total = end == null
        ? null
        : TransactionsDao.occurrenceCount(rule, DateTime.parse(end));
    return (
      posted: total == null ? posted : posted.clamp(0, total),
      total: total,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(recurringRulesProvider);
    final dao = ref.read(transactionsDaoProvider);
    final gray = context.colors.onSurfaceVariant;
    final units = {
      for (final unit
          in ref.watch(currenciesProvider).value ?? const <Currency>[])
        unit.code: unit,
    };
    final wallets = {
      for (final item
          in ref
                  .watch(
                    walletsWithIconProvider(
                      const WalletFilter(includeArchived: true),
                    ),
                  )
                  .value ??
              const <WalletWithIcon>[])
        item.wallet.id: item.wallet.currency,
    };
    final dates = ref.watch(_ruleDatesProvider).value;
    final datesByRule = <int, List<RecurringRuleDate>>{};
    if (dates != null) {
      for (final date in dates) {
        datesByRule.putIfAbsent(date.ruleId, () => []).add(date);
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Recurring')),
        titleTextStyle: context.pageTitleStyle,
        centerTitle: true,
      ),
      body: rules.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Text(context.tr('Could not load recurring transactions.')),
        ),
        data: (list) {
          if (list.isEmpty) {
            return Center(
              child: Padding(
                padding: AppDimensions.formHorizontalPadding,
                child: Text(
                  context.tr(
                    'No recurring transactions yet.\nTurn on "Repeat" when you add one.',
                  ),
                  textAlign: TextAlign.center,
                  style: context.text.bodyMedium?.copyWith(color: gray),
                ),
              ),
            );
          }
          return ListView.separated(
            padding: AppDimensions.formHorizontalPadding.copyWith(
              top: AppDimensions.space16,
              bottom: AppDimensions.space16,
            ),
            itemCount: list.length,
            separatorBuilder: (_, _) =>
                const SizedBox(height: AppDimensions.space8),
            itemBuilder: revealItems((_, i) {
              final r = list[i];
              final code = wallets[r.walletId];
              final unit = units[code];
              final money = unit == null
                  ? null
                  : '${unit.symbol} ${formatMinorAmount(r.amountMinor, unit.minorUnit)}';
              final progress = _progress(r, datesByRule[r.id]);
              final total = progress?.total;
              final percent = total == null || total == 0
                  ? null
                  : progress!.posted / total;
              final title = (r.note?.trim().isNotEmpty ?? false)
                  ? r.note!
                  : context.tr(r.type.name);
              final color = switch (r.type) {
                TxType.expense => context.extra.error.onContainer,
                TxType.income => context.extra.success.onContainer,
                TxType.transfer => context.extra.info.onContainer,
              };
              return Dismissible(
                key: ValueKey('rule-${r.id}'),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: AlignmentDirectional.centerEnd,
                  padding: const EdgeInsetsDirectional.only(
                    end: AppDimensions.space16,
                  ),
                  decoration: BoxDecoration(
                    color: context.colors.error,
                    borderRadius: AppDimensions.controlRadius,
                  ),
                  child: Icon(
                    PhosphorIconsBold.trash,
                    color: context.colors.onError,
                  ),
                ),
                confirmDismiss: (_) async =>
                    await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text(context.tr('Delete this rule?')),
                        content: Text(
                          context.tr(
                            'Transactions already created stay. No new ones will be added.',
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: Text(context.tr('Cancel')),
                          ),
                          FilledButton(
                            style: AppTheme.destructiveConfirmation(context),
                            onPressed: () => Navigator.pop(ctx, true),
                            child: Text(context.tr('Delete')),
                          ),
                        ],
                      ),
                    ) ??
                    false,
                onDismissed: (_) => dao.deleteRule(r.id),
                child: FormFieldSurface(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppDimensions.space16,
                      AppDimensions.space16,
                      AppDimensions.space8,
                      AppDimensions.space16,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.titleSmall?.copyWith(
                                  color: r.isActive
                                      ? context.colors.onSurface
                                      : gray,
                                ),
                              ),
                              if (money != null) ...[
                                const SizedBox(height: AppDimensions.space8),
                                MoneyText(
                                  money,
                                  style: context.text.bodyMedium?.copyWith(
                                    color: r.isActive ? color : gray,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: AppTypography.tabularFigures,
                                  ),
                                ),
                              ],
                              const SizedBox(height: AppDimensions.space8),
                              Text(
                                r.isActive
                                    ? context.tr('{0} · next {1}', [
                                        _every(r),
                                        (isChinese
                                                ? DateFormat.yMMMd()
                                                : DateFormat(
                                                    'd MMM yyyy',
                                                    appLocaleName,
                                                  ))
                                            .format(
                                              DateTime.parse(r.nextDueDate),
                                            ),
                                      ])
                                    : context.tr('{0} · paused or finished', [
                                        _every(r),
                                      ]),
                                style: context.text.bodySmall?.copyWith(
                                  color: gray,
                                ),
                              ),
                              if (progress != null) ...[
                                const SizedBox(height: AppDimensions.space8),
                                Text(
                                  percent == null
                                      ? context.tr('{0} posted', [
                                          progress.posted,
                                        ])
                                      : context.tr('{0}/{1} posted · {2}%', [
                                          progress.posted,
                                          total,
                                          (percent * 100).round(),
                                        ]),
                                  style: context.text.bodySmall?.copyWith(
                                    color: gray,
                                  ),
                                ),
                                if (percent != null) ...[
                                  const SizedBox(height: AppDimensions.space4),
                                  ExcludeSemantics(
                                    child: LinearProgressIndicator(
                                      value: percent,
                                    ),
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                        Pressable.feedback(
                          child: Switch(
                            value: r.isActive,
                            onChanged: (v) => dao.setRuleActive(r.id, v),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}
