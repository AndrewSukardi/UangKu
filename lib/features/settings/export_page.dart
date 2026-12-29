import 'dart:isolate';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/profile_providers.dart';
import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/services/export/statement.dart';
import 'package:UangKu/services/export/statement_pdf.dart';
import 'package:UangKu/services/export/transaction_export.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/app_date_picker.dart';
import 'package:UangKu/widgets/app_snack_bar.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/preference_panel.dart';
import 'package:UangKu/widgets/wallet_picker_row.dart';

class ExportPage extends ConsumerStatefulWidget {
  const ExportPage({super.key});
  @override
  ConsumerState<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends ConsumerState<ExportPage> {
  static const _files = MethodChannel('com.andrew.uangku/backups');
  final _feedback = GlobalKey<AppSnackBarHostState>();
  final _today = DateUtils.dateOnly(DateTime.now());
  late DateTimeRange _range = DateTimeRange(
    start: DateTime(_today.year, _today.month),
    end: _today,
  );
  Set<int>? _selection;
  ExportFormat _format = ExportFormat.pdf;
  bool _working = false;

  Future<void> _pickDates() async {
    final result = await showAppDateRangePicker(
      context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
      initialDateRange: _range,
    );
    if (mounted && result != null) setState(() => _range = result);
  }

  Future<void> _export(Set<int> ids) async {
    if (_working || ids.isEmpty) return;
    _feedback.currentState?.dismiss();
    setState(() => _working = true);
    try {
      final db = ref.read(appDatabaseProvider);
      final name = ref.read(profileNameProvider);
      final base = ref.read(settingProvider(defaultCurrencyKey)) ?? 'IDR';
      final generated = DateTime.now();
      await WidgetsBinding.instance.endOfFrame;
      final data = await TransactionExport.load(
        db,
        from: _range.start,
        through: _range.end,
        walletIds: ids,
        format: _format,
      );
      if (!mounted) return;
      if (data.transactions.isEmpty && _format == ExportFormat.csv) {
        _feedback.currentState?.show(
          context.tr('No transactions match these filters.'),
          error: true,
        );
        return;
      }
      final bytes = _format == ExportFormat.csv
          ? await Isolate.run(data.csv)
          : await generateStatement(data, name, base, generated);
      if (!mounted) return;
      final destination = await _files.invokeMethod<String>('save', {
        'name': data.filename(_format, generated),
        'bytes': bytes,
        'mimeType': _format == ExportFormat.pdf
            ? 'application/pdf'
            : 'text/csv',
      });
      if (mounted && destination != null) {
        _feedback.currentState?.show(
          context.tr('{0} saved', [_format.name.toUpperCase()]),
        );
      }
    } on MissingStatementRate catch (e) {
      if (mounted) {
        _feedback.currentState?.show(
          context.tr(
            'Add a {0} to {1} exchange rate in Currency, or export as CSV.',
            [e.from, e.to],
          ),
          error: true,
        );
      }
    } catch (_) {
      if (mounted) {
        _feedback.currentState?.show(
          context.tr('Could not export the file. Check storage and try again.'),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wallets = ref.watch(
      walletsWithIconProvider(const WalletFilter(includeArchived: true)),
    );
    final items =
        wallets.value?.map((item) => item.wallet).toList() ?? <Wallet>[];
    final all = items.map((w) => w.id).toSet();
    final selected =
        _selection?.intersection(all) ??
        {
          for (final w in items)
            if (!w.isArchived) w.id,
        };
    final date = DateFormat.yMMMd(appLocaleName);
    final range = '${date.format(_range.start)} – ${date.format(_range.end)}';
    return PopScope(
      canPop: !_working,
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          titleTextStyle: context.pageTitleStyle,
          title: Text(context.tr('Export transactions')),
        ),
        body: SafeArea(
          child: AppSnackBarHost(
            key: _feedback,
            inline: true,
            child: AbsorbPointer(
              absorbing: _working,
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: AppDimensions.formHorizontalPadding.copyWith(
                        top: 20,
                        bottom: 12,
                      ),
                      children: [
                        PreferenceHeading(context.tr('Date range')),
                        const SizedBox(height: 8),
                        PreferencePanel(
                          child: PreferenceRow(
                            leading: const Icon(
                              PhosphorIconsRegular.calendarBlank,
                            ),
                            title: range,
                            onTap: _pickDates,
                          ),
                        ),
                        const SizedBox(height: 20),
                        PreferenceHeading(context.tr('Wallets')),
                        const SizedBox(height: 8),
                        if (items.isEmpty)
                          if (wallets.isLoading)
                            const LinearProgressIndicator()
                          else
                            Text(context.tr('No wallets available'))
                        else ...[
                          PickerChoiceRow(
                            showSelectionIcon: false,
                            leading: const Icon(PhosphorIconsRegular.wallet),
                            title: Text(context.tr('All wallets')),
                            detail: Text('${selected.length} / ${all.length}'),
                            selected: selected.length == all.length,
                            multiSelect: true,
                            onTap: () => setState(
                              () => _selection = selected.length == all.length
                                  ? <int>{}
                                  : all,
                            ),
                          ),
                          for (final w in items) ...[
                            const SizedBox(height: 6),
                            WalletPickerRow(
                              showSelectionIcon: false,
                              type: w.type,
                              name: w.name,
                              detail: w.isArchived
                                  ? '${w.currency} · ${context.tr('Archived')}'
                                  : w.currency,
                              selected: selected.contains(w.id),
                              multiSelect: true,
                              onTap: () => setState(
                                () => _selection = selected.contains(w.id)
                                    ? (selected..remove(w.id))
                                    : (selected..add(w.id)),
                              ),
                            ),
                          ],
                        ],
                        const SizedBox(height: 20),
                        PreferenceHeading(context.tr('File format')),
                        for (final format in ExportFormat.values) ...[
                          const SizedBox(height: 8),
                          PickerChoiceRow(
                            showSelectionIcon: false,
                            leading: Icon(
                              format == ExportFormat.pdf
                                  ? PhosphorIconsRegular.filePdf
                                  : PhosphorIconsRegular.fileCsv,
                            ),
                            title: Text(format.name.toUpperCase()),
                            detail: Text(
                              context.tr(
                                format == ExportFormat.pdf
                                    ? 'Statement with balances and spending'
                                    : 'Transaction details and wallets only',
                              ),
                            ),
                            selected: _format == format,
                            onTap: () => setState(() => _format = format),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: AppDimensions.formHorizontalPadding.copyWith(
                      top: 8,
                      bottom: 16,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          context.tr(
                            'Exported files are not encrypted. Choose a private location.',
                          ),
                          textAlign: TextAlign.center,
                          style: context.text.bodySmall?.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          onPressed: selected.isEmpty || _working
                              ? null
                              : () => _export(selected),
                          icon: _working
                              ? const SizedBox.square(
                                  dimension: 19,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(PhosphorIconsRegular.downloadSimple),
                          label: Text(
                            _working
                                ? context.tr('Creating {0}…', [
                                    _format.name.toUpperCase(),
                                  ])
                                : context.tr('Choose where to save'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
