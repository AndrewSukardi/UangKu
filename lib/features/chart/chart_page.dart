import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/form_type_tabs.dart';
import 'package:UangKu/widgets/main_header.dart';

import 'analytics_period.dart';
import 'analytics_picker.dart';
import 'chart_calendar.dart';
import 'chart_components.dart';
import 'chart_insights.dart';

class AnalyticsPage extends ConsumerStatefulWidget {
  const AnalyticsPage({super.key});

  @override
  ConsumerState<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends ConsumerState<AnalyticsPage> {
  var _period = AnalyticsPeriod.month;
  final _ranges = <AnalyticsPeriod, DateTimeRange>{};
  late DateTime _calendarDay = DateUtils.dateOnly(DateTime.now());
  String? _currency;
  bool _pickedCurrency = false;

  void _openCalendar(Map<String, Currency> currencies) {
    Navigator.of(context, rootNavigator: true).push(
      AppRoute.slideUp<void>(
        Scaffold(
          appBar: AppBar(title: Text(tr('Calendar'))),
          body: SafeArea(
            child: StatefulBuilder(
              builder: (context, update) => ChartCalendar(
                day: _calendarDay,
                currencies: currencies,
                onDayChanged: (day) => update(() => _calendarDay = day),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final range =
        _ranges[_period] ??
        (_period == AnalyticsPeriod.custom
            ? null
            : _period.rangeStartingAt(_period.startOf(today)));
    final currencies = <String, Currency>{
      for (final unit
          in ref.watch(currenciesProvider).value ?? const <Currency>[])
        unit.code: unit,
    };
    return Scaffold(
      appBar: MainHeader(
        title: context.tr('Analytics'),
        actions: [
          IconButton(
            tooltip: context.tr('Calendar'),
            onPressed: () => _openCalendar(currencies),
            icon: const Icon(PhosphorIconsRegular.calendarBlank),
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: AppDimensions.formHorizontalPadding.copyWith(
                top: AppDimensions.space8,
                bottom: AppDimensions.space8,
              ),
              child: Reveal(
                child: FormTypeTabs(
                  labels: {
                    AnalyticsPeriod.week: context.tr('Week'),
                    AnalyticsPeriod.month: context.tr('Month'),
                    AnalyticsPeriod.year: context.tr('Year'),
                    AnalyticsPeriod.custom: context.tr('Custom'),
                  },
                  selected: _period,
                  onSelected: (period) => setState(() => _period = period),
                ),
              ),
            ),
            Padding(
              padding: AppDimensions.formHorizontalPadding.copyWith(
                bottom: AppDimensions.space8,
              ),
              child: Reveal(
                child: AnalyticsPicker(
                  period: _period,
                  range: range,
                  onChanged: (value) =>
                      setState(() => _ranges[_period] = value),
                ),
              ),
            ),
            if (range == null)
              ChartNotice(
                context.tr(
                  'Choose a start and end date to see your analytics.',
                ),
              )
            else
              Expanded(
                child: ChartInsights(
                  key: ValueKey((_period, range)),
                  range: range,
                  period: _period,
                  currencyCode: _currency,
                  useDefaultCurrency: !_pickedCurrency,
                  currencies: currencies,
                  onCurrencyChanged: (code) => setState(() {
                    _pickedCurrency = true;
                    _currency = code;
                  }),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
