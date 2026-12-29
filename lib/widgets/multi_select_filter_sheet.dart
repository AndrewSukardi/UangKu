import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/local_day.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/action_footer.dart';
import 'package:UangKu/widgets/app_date_picker.dart';
import 'package:UangKu/widgets/category_filter.dart';
import 'package:UangKu/widgets/filter_pill.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/widgets/picker_sheet_header.dart';
import 'package:UangKu/widgets/picker_sheet_layout.dart';
import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/widgets/wallet_icon.dart';
import 'package:UangKu/widgets/wallet_picker_row.dart';

/// The preview and the returned value are built from the same draft.
class MultiSelectFilterSheet<T extends Object, F extends Object>
    extends ConsumerStatefulWidget {
  const MultiSelectFilterSheet({
    super.key,
    this.minimal = false,
    required this.title,
    required this.typeLabel,
    required this.typeOptions,
    this.allTypesLabel,
    this.walletGroup,
    this.monthOptions = const [],
    this.monthHint,
    required this.initialTypes,
    required this.initialWallets,
    this.initialCategories,
    this.initialMonths = const {},
    this.initialRange,
    required this.createFilter,
    required this.resultLabel,
  });

  /// Leave only the drag handle and spacing around the filter groups.
  final bool minimal;
  final String title, typeLabel;
  final String? monthHint, allTypesLabel;

  /// A single-choice grouping of wallets, such as their currency.
  final T Function(Wallet)? walletGroup;
  final Map<T, String> typeOptions;
  final Iterable<DateTime> monthOptions;
  final Set<T> initialTypes;
  final Set<int> initialWallets;
  final Set<int>? initialCategories;
  final Set<DateTime> initialMonths;
  final DateTimeRange? initialRange;
  final F Function(
    Set<T> types,
    Set<int> wallets,
    Set<int> categories,
    Set<DateTime> months,
    DateTimeRange? range,
  )
  createFilter;
  final String? Function(WidgetRef ref, F filter) resultLabel;

  @override
  ConsumerState<MultiSelectFilterSheet<T, F>> createState() =>
      _MultiSelectFilterSheetState<T, F>();
}

class _MultiSelectFilterSheetState<T extends Object, F extends Object>
    extends ConsumerState<MultiSelectFilterSheet<T, F>> {
  late Set<T> _types = widget.initialTypes;
  late Set<int> _wallets = widget.initialWallets;
  late Set<int> _categories = widget.initialCategories ?? const {};
  late Set<DateTime> _months = widget.initialMonths;
  late DateTimeRange? _range = widget.initialRange;

  Future<void> _pickRange() async {
    final dates = await showAppDateRangePicker(
      context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
      initialDateRange: _range,
    );
    if (mounted && dates != null) _setRange(dates);
  }

  void _setRange(DateTimeRange? dates) => setState(() {
    _months = {};
    _range = dates;
  });

  Future<void> _pickMonths(DateTime today) async {
    final months = <DateTime>{
      ..._months,
      DateTime(today.year, today.month),
      for (final date in widget.monthOptions) DateTime(date.year, date.month),
    }.toList()..sort((a, b) => b.compareTo(a));
    final format = DateFormat.yMMMM(appLocaleName);
    final draft = {..._months};
    final result = await showPickerSheet<Set<DateTime>>(
      context: context,
      compactMaxFraction: .9,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => PickerSheetBody(
          title: context.tr('Choose months'),
          subtitle: widget.monthHint,
          footer: PickerApplyFooter(
            onApply: () => Navigator.pop(context, draft),
          ),
          child: PickerChoiceList(
            hasFooter: true,
            itemCount: months.length,
            itemBuilder: (_, index) {
              final month = months[index];
              return PickerChoiceRow(
                leading: const Icon(PhosphorIconsRegular.calendarBlank),
                title: Text(format.format(month)),
                selected: draft.contains(month),
                multiSelect: true,
                onTap: () => update(() => _toggle(draft, month)),
              );
            },
          ),
        ),
      ),
    );
    if (mounted &&
        result != null &&
        (result.isNotEmpty || _months.isNotEmpty)) {
      setState(() {
        _months = result;
        _range = null;
      });
    }
  }

  Future<void> _searchWallets(List<WalletWithIcon> items) async {
    final draft = {..._wallets};
    var query = '';
    final result = await showPickerSheet<Set<int>>(
      context: context,
      compactMaxFraction: .9,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final visible = items
              .map((item) => item.wallet)
              .where((wallet) => wallet.name.toLowerCase().contains(query))
              .toList();
          return SearchablePickerSheet(
            title: context.tr('Choose wallets'),
            searchHint: context.tr('Search wallets'),
            onSearchChanged: (text) =>
                update(() => query = text.trim().toLowerCase()),
            footer: PickerApplyFooter(
              onApply: () => Navigator.pop(context, draft),
            ),
            results: visible.isEmpty
                ? PickerEmptyState(context.tr('No wallets found'))
                : PickerChoiceList(
                    hasFooter: true,
                    itemCount: visible.length,
                    itemBuilder: (_, index) {
                      final wallet = visible[index];
                      return WalletPickerRow(
                        type: wallet.type,
                        name: wallet.name,
                        detail: wallet.currency,
                        selected: draft.contains(wallet.id),
                        multiSelect: true,
                        onTap: () => update(() => _toggle(draft, wallet.id)),
                      );
                    },
                  ),
          );
        },
      ),
    );
    if (mounted && result != null) _selectWallets(result, items);
  }

  void _selectWallets(Set<int> ids, List<WalletWithIcon> items) {
    setState(() {
      _wallets = ids;
      final group = widget.walletGroup;
      if (group != null &&
          _types.isNotEmpty &&
          items.any(
            (item) =>
                ids.contains(item.wallet.id) &&
                !_types.contains(group(item.wallet)),
          )) {
        _types = {};
      }
    });
  }

  void _selectType(T type, List<WalletWithIcon> items) {
    setState(() {
      final group = widget.walletGroup;
      if (group != null) {
        _types = {type};
        _wallets = {
          for (final item in items)
            if (_wallets.contains(item.wallet.id) && group(item.wallet) == type)
              item.wallet.id,
        };
      } else {
        _types = {..._types};
        _toggle(_types, type);
        if (_types.length == widget.typeOptions.length) _types = {};
      }
    });
  }

  static void _toggle<V>(Set<V> values, V value) {
    if (!values.remove(value)) values.add(value);
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(localDayProvider);
    final wallets =
        ref
            .watch(
              walletsWithIconProvider(
                const WalletFilter(includeArchived: true),
              ),
            )
            .value ??
        const <WalletWithIcon>[];
    final monday = DateTime(
      today.year,
      today.month,
      today.day - today.weekday + 1,
    );
    final presets = {
      context.tr('Today'): DateTimeRange(start: today, end: today),
      context.tr('This week'): DateTimeRange(
        start: monday,
        end: DateTime(monday.year, monday.month, monday.day + 6),
      ),
      context.tr('This month'): DateTimeRange(
        start: DateTime(today.year, today.month),
        end: DateTime(today.year, today.month + 1, 0),
      ),
      context.tr('Last 30 days'): DateTimeRange(
        start: DateTime(today.year, today.month, today.day - 29),
        end: today,
      ),
    };
    final custom = _range != null && !presets.containsValue(_range);
    final categories = widget.initialCategories == null
        ? null
        : ref.watch(filterCategoriesProvider);
    final active =
        (_types.isEmpty ? 0 : 1) +
        (_wallets.isEmpty ? 0 : 1) +
        (_categories.isEmpty ? 0 : 1) +
        (_range == null && _months.isEmpty ? 0 : 1);
    final filter = widget.createFilter(
      _types,
      _wallets,
      _categories,
      _months,
      _range,
    );
    final label = widget.resultLabel(ref, filter);
    const divider = Divider(height: 1);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FilterHeader(
          title: widget.title,
          active: active,
          showCloseButton: !widget.minimal,
        ),
        if (!widget.minimal) divider,
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppDimensions.space16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppDimensions.space16,
              children: [
                if (widget.typeOptions.isNotEmpty)
                  _FilterGroup(
                    label: widget.typeLabel,
                    hint: widget.walletGroup == null
                        ? context.tr('Select one or more')
                        : null,
                    children: [
                      FilterPill(
                        label: widget.allTypesLabel ?? context.tr('All types'),
                        selected: _types.isEmpty,
                        onPressed: () => setState(() => _types = {}),
                      ),
                      for (final entry in widget.typeOptions.entries)
                        FilterPill(
                          label: entry.value,
                          selected: _types.contains(entry.key),
                          onPressed: () => _selectType(entry.key, wallets),
                        ),
                    ],
                  ),
                _FilterGroup(
                  label: context.tr('Wallet'),
                  hint: context.tr('Tap to toggle'),
                  children: [
                    FilterPill(
                      label: context.tr('All wallets'),
                      icon: const Icon(
                        PhosphorIconsRegular.wallet,
                        size: AppDimensions.space16,
                      ),
                      selected: _wallets.isEmpty,
                      onPressed: () => setState(() => _wallets = {}),
                    ),
                    for (final (i, item) in wallets.indexed)
                      if (i < 6 || _wallets.contains(item.wallet.id))
                        FilterPill(
                          label: item.wallet.name,
                          icon: WalletSymbol(
                            type: item.wallet.type,
                            size: AppDimensions.space16,
                          ),
                          selected: _wallets.contains(item.wallet.id),
                          onPressed: () {
                            final ids = {..._wallets};
                            _toggle(ids, item.wallet.id);
                            _selectWallets(ids, wallets);
                          },
                        ),
                    if (wallets.length > 6)
                      FilterPill(
                        label: context.tr('All {0} wallets', [wallets.length]),
                        selected: false,
                        icon: const Icon(
                          PhosphorIconsRegular.magnifyingGlass,
                          size: AppDimensions.space16,
                        ),
                        onPressed: () => _searchWallets(wallets),
                      ),
                  ],
                ),
                if (categories != null)
                  _FilterGroup(
                    label: context.tr('Category'),
                    hint: context.tr('Select one or more'),
                    children:
                        categories.value?.pills(
                          context,
                          _categories,
                          (ids) => setState(() => _categories = ids),
                        ) ??
                        [
                          if (categories.hasError)
                            Text(context.tr('Could not load categories'))
                          else
                            const LinearProgressIndicator(),
                        ],
                  ),
                if (widget.monthHint != null)
                  _FilterGroup(
                    label: context.tr('Date range'),
                    children: [
                      FilterPill(
                        label: context.tr('All dates'),
                        selected: _range == null && _months.isEmpty,
                        onPressed: () => _setRange(null),
                      ),
                      for (final entry in presets.entries)
                        FilterPill(
                          label: entry.key,
                          selected: _range == entry.value,
                          onPressed: () => _setRange(entry.value),
                        ),
                      FilterPill(
                        label: custom
                            ? _rangeLabel(_range!)
                            : context.tr('Custom'),
                        icon: const Icon(
                          PhosphorIconsRegular.calendarBlank,
                          size: AppDimensions.space16,
                        ),
                        selected: custom,
                        onPressed: _pickRange,
                      ),
                      FilterPill(
                        label: switch (_months.length) {
                          0 => context.tr('Months'),
                          1 => DateFormat.yMMMM(
                            appLocaleName,
                          ).format(_months.single),
                          _ => context.tr('{0} months', [_months.length]),
                        },
                        icon: const Icon(
                          PhosphorIconsRegular.calendarDots,
                          size: AppDimensions.space16,
                        ),
                        selected: _months.isNotEmpty,
                        onPressed: () => _pickMonths(today),
                      ),
                    ],
                  ),
              ].staggered(dy: 0),
            ),
          ),
        ),
        if (!widget.minimal) divider,
        Padding(
          padding: AppDimensions.formHorizontalPadding.copyWith(
            top: AppDimensions.space8,
            bottom: AppDimensions.space16,
          ),
          child: Row(
            spacing: AppDimensions.space8,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(
                  context,
                  widget.createFilter(<T>{}, {}, {}, {}, null),
                ),
                child: Text(context.tr('Reset')),
              ),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, filter),
                  child: Text(
                    label ?? context.tr('Apply filters'),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _rangeLabel(DateTimeRange range) {
  final format = DateFormat.yMMMd(appLocaleName);
  return DateUtils.isSameDay(range.start, range.end)
      ? format.format(range.start)
      : '${format.format(range.start)} – ${format.format(range.end)}';
}

class _FilterHeader extends StatelessWidget {
  const _FilterHeader({
    required this.title,
    required this.active,
    required this.showCloseButton,
  });
  final String title;
  final int active;
  final bool showCloseButton;

  @override
  Widget build(BuildContext context) {
    final sheet = PickerExpansion.of(context);
    final progress = sheet?.progress ?? 0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: sheet?.toggle,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (progress < 1)
            ClipRect(
              child: Align(
                heightFactor: 1 - progress,
                child: const PickerGrabHandle(),
              ),
            ),
          Padding(
            padding: EdgeInsetsDirectional.only(
              start: AppDimensions.space16,
              end: showCloseButton
                  ? AppDimensions.space8
                  : AppDimensions.space16,
              top: showCloseButton ? 0 : AppDimensions.space8,
              bottom: AppDimensions.space8,
            ),
            child: Row(
              spacing: AppDimensions.space8,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: AppDimensions.space8,
                    runSpacing: AppDimensions.space4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(title, style: context.text.titleLarge),
                      ),
                      if (active > 0)
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: context.colors.primaryContainer,
                            borderRadius: AppDimensions.controlRadius,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppDimensions.space8,
                              vertical: AppDimensions.space4,
                            ),
                            child: Text(
                              context.tr('{0} active', [active]),
                              style: context.text.labelSmall?.copyWith(
                                color: context.colors.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (showCloseButton) const PickerCloseButton(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterGroup extends StatelessWidget {
  const _FilterGroup({required this.label, this.hint, required this.children});
  final String label;
  final String? hint;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppDimensions.space4,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppDimensions.space8,
        children: [
          Semantics(
            header: true,
            child: Text(
              label,
              style: context.text.labelMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
          if (hint != null)
            Text(
              hint!,
              style: context.text.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
      Wrap(spacing: AppDimensions.space8, children: children),
    ],
  );
}
