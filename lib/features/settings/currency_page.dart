import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/l10n/display_names.dart';
import 'package:UangKu/widgets/currency_rate_field.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:UangKu/core/database/exchange_rates.dart';
import 'package:UangKu/widgets/number_pad.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/features/form_page_scaffold.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/theme/app_colors.dart' show AppColorPair;
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/action_footer.dart';
import 'package:UangKu/widgets/add_icon_button.dart';
import 'package:UangKu/widgets/form_field_surface.dart';
import 'package:UangKu/widgets/form_type_tabs.dart';
import 'package:UangKu/widgets/option_picker_field.dart';
import 'package:UangKu/widgets/section_heading.dart';

const _shortcuts = {'0': '0', '00': '00', '000': '000'};

class CurrencyPage extends ConsumerWidget {
  const CurrencyPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currencies = ref.watch(currenciesProvider);
    final preferred = ref.watch(settingProvider(defaultCurrencyKey)) ?? 'IDR';
    final rates = ref.watch(rateBookProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Currency')),
        titleTextStyle: context.pageTitleStyle,
        centerTitle: true,
        actionsPadding: const EdgeInsetsDirectional.only(
          end: AppDimensions.space8,
        ),
        actions: [
          AddIconButton(
            tooltip: context.tr('Add currency'),
            onPressed: () => Navigator.of(
              context,
            ).push(AppRoute.slideUp<void>(const _AddCurrencyPage())),
          ),
        ],
      ),
      body: SafeArea(
        child: currencies.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) =>
              Center(child: Text(context.tr('Could not load currencies.'))),
          data: (items) {
            if (items.isEmpty) {
              return Center(child: Text(context.tr('No currencies yet.')));
            }
            final base =
                items.where((c) => c.code == preferred).firstOrNull ??
                items.first;
            final book = rates.value;
            final others = items.where((c) => c.code != base.code).toList()
              ..sort((a, b) {
                final aSaved = book?.rate(a.code, base.code) != null;
                final bSaved = book?.rate(b.code, base.code) != null;
                if (aSaved != bSaved) return aSaved ? -1 : 1;
                return a.code.compareTo(b.code);
              });
            final otherPairs =
                book
                    ?.savedPairs(base.code)
                    .where((pair) => pair.to.code != base.code)
                    .toList() ??
                const <CurrencyPair>[];
            return ListView(
              padding: AppDimensions.formHorizontalPadding.copyWith(
                top: AppDimensions.space16,
                bottom: AppDimensions.space24,
              ),
              children: [
                _BaseCurrency(base: base, items: items),
                const SizedBox(height: AppDimensions.space24),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppDimensions.space8,
                  children: [
                    SectionHeading(title: context.tr('Other currencies')),
                    Text(
                      context.tr('Rate & pad key'),
                      style: context.text.labelSmall,
                    ),
                  ],
                ),
                const SizedBox(height: AppDimensions.space8),
                if (rates.hasError)
                  Text(context.tr('Could not load exchange rates.')),
                if (others.isNotEmpty)
                  FormFieldSurface(
                    child: Column(
                      children: [
                        for (final (index, unit) in others.indexed) ...[
                          if (index > 0) const Divider(height: 1),
                          _CurrencyRow(
                            unit: unit,
                            base: base,
                            rate: book?.rate(unit.code, base.code),
                            loading: book == null && !rates.hasError,
                            unavailable: rates.hasError,
                            accent: index.isEven
                                ? context.extra.aqua
                                : context.extra.mint,
                          ),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: AppDimensions.space16),
                FormFieldSurface(
                  child: Padding(
                    padding: const EdgeInsets.all(AppDimensions.space16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: AppDimensions.space8,
                      children: [
                        Icon(
                          PhosphorIconsRegular.info,
                          color: context.extra.primaryAction,
                        ),
                        Expanded(
                          child: Text(
                            context.tr(
                              'Tap a pill to cycle the bottom-left key through 0, 00 and 000. Tap a currency to set or update its exchange rate.',
                            ),
                            style: context.text.bodySmall?.copyWith(
                              color: context.colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (otherPairs.isNotEmpty) ...[
                  const SizedBox(height: AppDimensions.space24),
                  SectionHeading(
                    title: context.tr('Other saved pairs'),
                    detail: '${otherPairs.length}',
                  ),
                  const SizedBox(height: AppDimensions.space8),
                  FormFieldSurface(
                    child: Column(
                      children: [
                        for (final (index, pair) in otherPairs.indexed) ...[
                          if (index > 0) const Divider(height: 1),
                          _RateRow(pair: pair, accent: context.extra.blue),
                        ],
                      ],
                    ),
                  ),
                ],
              ].staggered(),
            );
          },
        ),
      ),
    );
  }
}

class _BaseCurrency extends ConsumerWidget {
  const _BaseCurrency({required this.base, required this.items});
  final Currency base;
  final List<Currency> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return OptionPickerField(
      showSelectionIcon: false,
      label: context.tr('Base currency'),
      leading: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppDimensions.space16),
        child: CircleAvatar(
          backgroundColor: context.colors.primaryContainer,
          foregroundColor: context.colors.onPrimaryContainer,
          child: const Icon(PhosphorIconsRegular.globe),
        ),
      ),
      optionLeading: (_) => const Icon(PhosphorIconsRegular.coins),
      trailing: DecoratedBox(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          color: context.colors.surfaceContainer,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.space16,
            vertical: AppDimensions.space8,
          ),
          child: Text(context.tr('Change'), style: context.text.labelSmall),
        ),
      ),
      footer: Padding(
        padding: AppDimensions.formHorizontalPadding.copyWith(
          top: AppDimensions.space4,
          bottom: AppDimensions.space4,
        ),
        child: Row(
          spacing: AppDimensions.space8,
          children: [
            Expanded(
              child: Text(
                context.tr('Amount pad bottom-left key'),
                style: context.text.bodyMedium,
              ),
            ),
            _ShortcutPill(unit: base, primary: true),
          ],
        ),
      ),
      searchHint: context.tr('Search currencies'),
      options: {
        for (final unit in items) unit.code: '${unit.code} (${unit.symbol})',
      },
      optionDescriptions: {
        for (final unit in items) unit.code: unit.displayName,
      },
      value: base.code,
      onSelected: (code) async {
        try {
          await ref
              .read(appPreferencesProvider.notifier)
              .set(defaultCurrencyKey, code);
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(context.tr('Could not save the base currency.')),
              ),
            );
          }
        }
      },
    );
  }
}

class _ShortcutPill extends ConsumerWidget {
  const _ShortcutPill({required this.unit, this.primary = false});
  final Currency unit;
  final bool primary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    return TextButton(
      key: ValueKey('shortcut-${unit.code}'),
      style: TextButton.styleFrom(
        backgroundColor: primary
            ? colors.primaryContainer
            : colors.surfaceContainer,
        foregroundColor: primary ? colors.onPrimaryContainer : colors.onSurface,
        minimumSize: const Size(
          AppDimensions.touchTarget,
          AppDimensions.space32,
        ),
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.space8),
        textStyle: context.text.labelMedium?.copyWith(
          fontFeatures: AppTypography.tabularFigures,
        ),
      ).copyWith(backgroundBuilder: context.glass?.buttonLayer()),
      onPressed: () async {
        try {
          await ref.read(appDatabaseProvider).cycleZeroShortcut(unit.code);
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  context.tr('Could not save the keypad shortcut.'),
                ),
              ),
            );
          }
        }
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: AppDimensions.space4,
        children: [
          if (primary)
            const Icon(
              PhosphorIconsRegular.numpad,
              size: AppDimensions.space16,
            ),
          Text(
            unit.zeroShortcut,
            semanticsLabel: context.tr('Change {0} keypad shortcut, {1}', [
              unit.code,
              unit.zeroShortcut,
            ]),
          ),
        ],
      ),
    );
  }
}

class _CurrencyRow extends StatelessWidget {
  const _CurrencyRow({
    required this.unit,
    required this.base,
    required this.rate,
    required this.loading,
    required this.unavailable,
    required this.accent,
  });

  final Currency unit, base;
  final ManualRate? rate;
  final bool loading, unavailable;
  final AppColorPair accent;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final quote = rate;
    return ListTile(
      key: ValueKey('currency-${unit.code}'),
      contentPadding: AppDimensions.formHorizontalPadding,
      horizontalTitleGap: AppDimensions.space8,
      leading: CircleAvatar(
        backgroundColor: quote == null
            ? colors.surfaceContainer
            : accent.container,
        foregroundColor: quote == null ? colors.onSurface : accent.onContainer,
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.space8),
          child: FittedBox(fit: BoxFit.scaleDown, child: Text(unit.symbol)),
        ),
      ),
      title: Text.rich(
        TextSpan(
          text: unit.code,
          children: [
            TextSpan(
              text: ' · ${unit.displayName}',
              style: context.text.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        style: context.text.titleSmall,
      ),
      subtitle: Text(
        quote != null
            ? '1 ${unit.code} = ${base.symbol} ${formatRate(quote)}'
            : loading
            ? context.tr('Loading rate…')
            : unavailable
            ? context.tr('Rate unavailable')
            : context.tr('No saved rate'),
        style: context.text.bodySmall?.copyWith(
          color: quote == null
              ? colors.onSurfaceVariant
              : context.extra.primaryAction,
          fontFeatures: AppTypography.tabularFigures,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: AppDimensions.space8,
        children: [
          _ShortcutPill(unit: unit),
          const Icon(
            PhosphorIconsRegular.caretRight,
            size: AppDimensions.space16,
          ),
        ],
      ),
      onTap: () =>
          RateEditor.show(context, source: unit.code, master: base.code),
    );
  }
}

class _AddCurrencyPage extends ConsumerStatefulWidget {
  const _AddCurrencyPage();

  @override
  ConsumerState<_AddCurrencyPage> createState() => _AddCurrencyPageState();
}

class _AddCurrencyPageState extends ConsumerState<_AddCurrencyPage> {
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _symbol = TextEditingController();
  final _decimals = TextEditingController(text: '2');
  String _zeroShortcut = '00';
  late final _changes = Listenable.merge([_code, _name, _symbol, _decimals]);
  static final _codePattern = RegExp(r'^[A-Z]{3}$');

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    _symbol.dispose();
    _decimals.dispose();
    super.dispose();
  }

  String? _validateCode(String? value) {
    final code = (value ?? '').trim().toUpperCase();
    if (!_codePattern.hasMatch(code)) return tr('Enter a three-letter code');
    final items = ref.read(currenciesProvider).value ?? const <Currency>[];
    return items.any((unit) => unit.code == code)
        ? tr('This currency already exists')
        : null;
  }

  String? _validateDecimals(String? value) {
    final count = int.tryParse(value ?? '');
    return count == null || count < 0 || count > 4
        ? tr('Enter 0 to 4 decimal places')
        : null;
  }

  Future<void> _save() async {
    final db = ref.read(appDatabaseProvider);
    final code = _code.text.trim().toUpperCase();
    final name = _name.text.trim();
    final symbol = _symbol.text.trim();
    final unit = int.parse(_decimals.text);
    await db.transaction(() async {
      final existing = await (db.select(
        db.currencies,
      )..where((row) => row.code.equals(code))).getSingleOrNull();
      if (existing != null) throw tr('This currency already exists.');
      await db
          .into(db.currencies)
          .insert(
            CurrenciesCompanion.insert(
              code: code,
              name: name,
              symbol: symbol,
              minorUnit: Value(unit),
              zeroShortcut: Value(_zeroShortcut),
            ),
          );
    });
  }

  @override
  Widget build(BuildContext context) => FormPageScaffold<void>(
    title: context.tr('Add currency'),
    saveLabel: context.tr('Save currency'),
    listenable: _changes,
    isValid: () =>
        _validateCode(_code.text) == null &&
        _name.text.trim().isNotEmpty &&
        _symbol.text.trim().isNotEmpty &&
        _validateDecimals(_decimals.text) == null,
    onSave: _save,
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppDimensions.space16,
      children: [
        AppField.text(
          label: context.tr('Currency code'),
          hint: context.tr('e.g. {0}', ['NZD']),
          controller: _code,
          isRequired: true,
          maxLength: 3,
          textCapitalization: TextCapitalization.characters,
          validator: _validateCode,
        ),
        AppField.text(
          label: context.tr('Currency name'),
          hint: context.tr('e.g. New Zealand Dollar'),
          controller: _name,
          isRequired: true,
          maxLength: 80,
        ),
        AppField.text(
          label: context.tr('Currency symbol'),
          hint: context.tr('e.g. {0}', [r'NZ$']),
          controller: _symbol,
          isRequired: true,
          maxLength: 12,
        ),
        AppField.number(
          label: context.tr('Decimal places'),
          hint: context.tr('e.g. {0}', [2]),
          controller: _decimals,
          isRequired: true,
          maxLength: 1,
          validator: _validateDecimals,
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppDimensions.space8,
          children: [
            FormFieldHeader(
              label: context.tr('Amount pad shortcut'),
              isRequired: true,
            ),
            FormTypeTabs(
              labels: _shortcuts,
              selected: _zeroShortcut,
              onSelected: (value) => setState(() => _zeroShortcut = value),
            ),
          ],
        ),
      ].staggered(dy: 0),
    ),
  );
}

class _RateRow extends StatelessWidget {
  const _RateRow({required this.pair, required this.accent});
  final CurrencyPair pair;
  final AppColorPair accent;

  @override
  Widget build(BuildContext context) {
    final from = pair.from;
    final to = pair.to;
    final updated = DateFormat.yMMMd(
      appLocaleName,
    ).format(fromDbLocal(pair.rate.since));
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: accent.container,
        foregroundColor: accent.onContainer,
        child: from.symbol.runes.length == 1
            ? Text(from.symbol)
            : const Icon(PhosphorIconsRegular.money),
      ),
      title: Text(
        '1 ${from.code} = ${to.symbol} ${formatRate(pair.rate)}',
        style: context.text.titleSmall,
      ),
      subtitle: Text(
        context.tr('Updated {0}', [updated]),
        style: context.text.bodySmall?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
      trailing: const Icon(
        PhosphorIconsRegular.caretRight,
        size: AppDimensions.space16,
      ),
      onTap: () => RateEditor.show(context, master: to.code, source: from.code),
    );
  }
}

class RateEditor extends ConsumerStatefulWidget {
  const RateEditor({super.key, required this.master, required this.source});
  final String master, source;

  static Future<void> show(
    BuildContext context, {
    required String master,
    required String source,
  }) => showDialog<void>(
    context: context,
    builder: (_) => RateEditor(master: master, source: source),
  );

  @override
  ConsumerState<RateEditor> createState() => _RateEditorState();
}

class _RateEditorState extends ConsumerState<RateEditor> {
  final _input = TextEditingController();
  late final _pad = DecimalAmountPadController.rate(_input);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _pad.dispose();
    _input.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    _pad.done();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(appDatabaseProvider)
          .saveRate(widget.source, widget.master, _input.text);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = tr('Could not save the exchange rate. Try again.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(rateBookProvider).value;
    final saved = book?.rate(widget.source, widget.master);
    return PopScope(
      canPop: !_saving,
      child: Dialog(
        insetPadding: const EdgeInsets.all(AppDimensions.space16),
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: AppDimensions.dialogHorizontalPadding.copyWith(
            top: AppDimensions.space24,
            bottom: AppDimensions.space16,
          ),
          child: ListenableBuilder(
            listenable: _pad,
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppDimensions.space16,
              children: [
                Text(
                  context.tr('Exchange rate'),
                  style: context.text.titleMedium,
                ),
                CurrencyRateField(
                  source: widget.source,
                  base: widget.master,
                  pad: _pad,
                  saved: saved,
                ),
                Text(
                  context.tr(
                    'Use a comma for decimals. Rates apply from the time you save them. Your first rate also covers earlier transactions.',
                  ),
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                if (_pad.isOpen)
                  NumberPad(
                    controller: _pad,
                    zeroShortcut: book?.currencies[widget.master]?.zeroShortcut,
                    enableCalculator: false,
                  ),
                if (_error case final message?)
                  Text(
                    message,
                    style: context.theme.inputDecorationTheme.errorStyle,
                  ),
                ActionFooter(
                  children: [
                    TextButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      child: Text(context.tr('Cancel')),
                    ),
                    FilledButton(
                      onPressed:
                          _saving || ManualRate.parse(_input.text) == null
                          ? null
                          : _save,
                      child: Text(context.tr('Save rate')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class MissingRates extends StatelessWidget {
  const MissingRates({super.key, required this.codes, required this.master});
  final Set<String> codes;
  final String master;
  @override
  Widget build(BuildContext context) => FormFieldSurface(
    child: ListTile(
      leading: Icon(
        PhosphorIconsRegular.currencyCircleDollar,
        color: context.extra.warning.foreground,
      ),
      title: Text(context.tr('Set rates for {0}', [codes.join(', ')])),
      subtitle: Text(
        context.tr('Add rates to combine amounts in {0}.', [master]),
      ),
      trailing: const Icon(PhosphorIconsRegular.caretRight),
      onTap: () =>
          RateEditor.show(context, master: master, source: codes.first),
    ),
  );
}
