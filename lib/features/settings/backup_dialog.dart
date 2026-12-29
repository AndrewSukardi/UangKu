import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/local_day.dart';
import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/services/backup/backup_cipher.dart';
import 'package:UangKu/services/backup/backup_data.dart';
import 'package:UangKu/services/backup/drive_backups.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/success_indicator.dart';

import 'backup_overview.dart';
import 'backup_setup.dart';

String backupError(BuildContext context, Object error) {
  if (error is DriveUnavailable) {
    final message = switch (error.issue) {
      DriveIssue.configuration =>
        'Google Drive is not configured for this build. Use Files instead.',
      DriveIssue.oauthClient =>
        'Google sign-in needs an OAuth configuration check. Share this code with support.',
      DriveIssue.noCredential =>
        'Google returned no sign-in credential. Check the Google account on this device and try again.',
      DriveIssue.signIn => 'Google sign-in failed. Choose your account again.',
      DriveIssue.authorization =>
        'Google could not confirm Drive access. Try signing in again.',
      DriveIssue.apiDisabled =>
        'The Google Drive API is disabled for this app. Contact the app developer.',
      DriveIssue.permission =>
        'Google requires permission to access UangKu backups. Sign in again and allow access.',
      DriveIssue.session => 'Google rejected this session. Sign in again.',
      DriveIssue.storage =>
        'Google Drive is full. Free up space and try again.',
      DriveIssue.busy => 'Google Drive is temporarily busy. Try again later.',
      DriveIssue.network =>
        'Could not reach Google Drive. Check your connection and try again.',
      DriveIssue.request =>
        'Google Drive rejected the request. Share this code with support.',
    };
    return '${context.tr(message)} (${error.diagnostic})';
  }
  return context.tr(switch (error) {
    SecretBoxAuthenticationError() => 'Incorrect password or damaged backup.',
    PendingRestoreException() =>
      'Data restored. Reopen UangKu to finish restoring settings.',
    SocketException() => 'Could not connect. Check Wi-Fi and try a new code.',
    FormatException() ||
    TypeError() => 'This backup or QR code is invalid or incompatible.',
    StateError(message: 'Backup exceeds the 32 MB limit.') =>
      'Backup exceeds the 32 MB limit.',
    _ => 'Could not complete the operation. Check storage and try again.',
  });
}

class BackupDialog extends ConsumerStatefulWidget {
  const BackupDialog.save({
    super.key,
    required this.password,
    required this.target,
  }) : read = null,
       allowMerge = false;

  const BackupDialog.restore({
    super.key,
    required Future<Uint8List> Function() this.read,
    required this.allowMerge,
  }) : password = null,
       target = null;

  final DriveSelection? target;
  final String? password;
  final bool allowMerge;
  final Future<Uint8List> Function()? read;

  @override
  ConsumerState<BackupDialog> createState() => _BackupDialogState();
}

class _BackupDialogState extends ConsumerState<BackupDialog> {
  late String _phase = widget.read == null
      ? 'Preparing backup…'
      : 'Reading backup…';
  late RestoreMode _mode = widget.allowMerge
      ? RestoreMode.merge
      : RestoreMode.replace;
  BackupData? _snapshot;
  BackupCounts? _result;
  String? _failure;
  String? _saved;
  double? _progress;
  bool _choosing = false;
  bool _restoreSettingsOnMerge = false;
  bool _appearanceError = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _run(widget.read == null ? _save : _read);
    });
  }

  Future<void> _run(Future<void> Function() task) async {
    try {
      await task();
    } catch (e) {
      if (mounted) setState(() => _failure = backupError(context, e));
    }
  }

  Future<void> _save() async {
    final date = DateTime.now();
    final freshness = ref.read(currentBackupsProvider.notifier);
    final revision = freshness.revision;
    final data = await BackupData.captureWithCounts(
      ref.read(appDatabaseProvider),
      ref.read(appPreferencesProvider.notifier),
      created: date,
    );
    if (!mounted) return;
    if (widget.password != null) setState(() => _phase = 'Encrypting backup…');
    final bytes = await BackupFile.save(data.bytes, widget.password);
    if (!mounted) return;
    setState(() => _phase = 'Saving backup…');
    String? destination;
    if (widget.target case final target?) {
      await target.drive.save(bytes, existing: target.backup);
      destination = 'Google Drive';
    } else {
      destination = await backupFiles.invokeMethod<String>('save', {
        'bytes': bytes,
        'name': BackupData.filename(date),
        'local': true,
      });
    }
    if (!mounted) return;
    if (destination == null) return Navigator.pop(context);
    final key = widget.target == null ? localBackupKey : cloudBackupKey;
    await ref
        .read(appPreferencesProvider.notifier)
        .set(key, '${date.toUtc().toIso8601String()}|$destination');
    if (!mounted) return;
    freshness.saved(key, revision);
    final when = backupDateLabel(
      context,
      date,
      ref.read(localDayProvider),
      ref.read(timeFormatProvider),
    );
    final where = destination == 'local'
        ? context.tr('On my phone')
        : context.tr(destination);
    setState(() {
      _saved = context.tr('Saved to {0} · {1}', [where, when]);
      _result = data.counts;
    });
  }

  Future<void> _read() async {
    final bytes = await widget.read!();
    if (!mounted) return;
    final backup = await BackupData.read(ref.read(appDatabaseProvider), bytes);
    if (!mounted) return;
    setState(() {
      _snapshot = backup;
      _choosing = true;
    });
  }

  Future<void> _restore() async {
    if (!_choosing) return;
    setState(() {
      _choosing = false;
      _phase = _mode == RestoreMode.merge
          ? 'Merging data…'
          : 'Restoring backup…';
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final counts = await _snapshot!.restore(
      ref.read(appDatabaseProvider),
      ref.read(appPreferencesProvider.notifier),
      mode: _mode,
      restoreSettingsOnMerge: _restoreSettingsOnMerge,
      onAppearanceError: () => _appearanceError = true,
      onProgress: (value) {
        if (mounted) setState(() => _progress = value);
      },
    );
    if (!mounted) return;
    ref.invalidate(cardAlertsProvider);
    ref.invalidate(walletBalancesProvider);
    ref.invalidate(budgetProgressProvider);
    setState(() => _result = counts);
  }

  String get _backupDate => context.tr('Backup from {0}', [
    ref.read(timeFormatProvider).dateAndTime(_snapshot!.created.toLocal()),
  ]);

  @override
  Widget build(BuildContext context) {
    final failure = _failure;
    final counts = _result;
    final merging = _mode == RestoreMode.merge;
    final busy = !_choosing && counts == null && failure == null;
    return PopScope(
      canPop: _choosing || failure != null,
      child: AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              if (busy) ...[
                const SizedBox(height: 12),
                const Center(
                  child: SizedBox.square(
                    dimension: 48,
                    child: CircularProgressIndicator(strokeWidth: 4),
                  ),
                ),
                const SizedBox(height: 2),
                Semantics(
                  liveRegion: true,
                  child: _heading(context.tr(_phase)),
                ),
                if (_progress case final fraction?)
                  LinearProgressIndicator(value: fraction),
              ] else if (failure != null) ...[
                Icon(
                  PhosphorIconsRegular.warningCircle,
                  size: 56,
                  color: context.colors.error,
                ),
                Text(failure, textAlign: TextAlign.center),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(context.tr('Done')),
                ),
              ] else if (_choosing) ...[
                _heading(context.tr('Restore backup?')),
                Text(
                  _backupDate,
                  textAlign: TextAlign.center,
                  style: context.text.bodySmall,
                ),
                _summary(_snapshot!.counts),
                if (widget.allowMerge)
                  PickerChoiceRow(
                    showSelectionIcon: false,
                    leading: const Icon(PhosphorIconsRegular.gitMerge),
                    title: Text(context.tr('Merge')),
                    selected: merging,
                    onTap: () => setState(() => _mode = RestoreMode.merge),
                  ),
                if (widget.allowMerge)
                  PickerChoiceRow(
                    showSelectionIcon: false,
                    leading: const Icon(PhosphorIconsRegular.arrowsClockwise),
                    title: Text(context.tr('Fully replace')),
                    selected: !merging,
                    onTap: () => setState(() => _mode = RestoreMode.replace),
                  ),
                if (merging)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _restoreSettingsOnMerge,
                    title: Text(
                      context.tr('Restore profile and settings'),
                      style: context.text.titleSmall,
                    ),
                    onChanged: (value) => setState(
                      () => _restoreSettingsOnMerge = value ?? false,
                    ),
                  ),
                Text(
                  context.tr(
                    !merging
                        ? 'This replaces all UangKu data, profile and settings on this phone. Changes made after the backup will be lost.'
                        : _restoreSettingsOnMerge
                        ? 'Add missing records and replace this phone’s profile and settings with the backup’s.'
                        : 'Add missing records. Keep this phone’s settings and existing versions of matching records.',
                  ),
                  style: context.text.bodySmall?.copyWith(
                    color: merging
                        ? context.colors.onSurfaceVariant
                        : context.colors.error,
                  ),
                ),
                FilledButton(
                  style: merging
                      ? null
                      : FilledButton.styleFrom(
                          backgroundColor: context.colors.error,
                          foregroundColor: context.colors.onError,
                        ),
                  onPressed: () => _run(_restore),
                  child: Text(
                    context.tr(
                      !widget.allowMerge
                          ? 'Restore'
                          : merging
                          ? 'Merge data'
                          : 'Replace all data',
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(context.tr('Cancel')),
                ),
              ] else ...[
                const Center(
                  child: SizedBox.square(
                    dimension: 104,
                    child: SuccessIndicator(),
                  ),
                ),
                Semantics(
                  liveRegion: true,
                  child: _heading(
                    context.tr(
                      _saved != null
                          ? 'Backup saved'
                          : merging
                          ? 'Merge complete'
                          : 'Backup restored.',
                    ),
                  ),
                ),
                Text(
                  _saved ?? _backupDate,
                  textAlign: TextAlign.center,
                  style: context.text.bodyMedium,
                ),
                if (merging)
                  Text(
                    context.tr('Added to this phone'),
                    textAlign: TextAlign.center,
                    style: context.text.labelLarge,
                  ),
                _summary(counts!),
                if (_appearanceError)
                  Text(
                    context.tr(
                      'Check your app icon and privacy screen in Settings. Your phone could not apply all appearance settings.',
                    ),
                    style: context.text.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(context.tr('Done')),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _heading(String title) =>
      Text(title, textAlign: TextAlign.center, style: context.text.titleLarge);

  Widget _summary(BackupCounts counts) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        spacing: 10,
        children: [
          _count(PhosphorIconsRegular.wallet, 'Wallets', counts.wallets),
          _count(
            PhosphorIconsRegular.receipt,
            'Transactions',
            counts.transactions,
          ),
        ],
      ),
    ),
  );

  Widget _count(IconData icon, String label, int count) => Row(
    spacing: 10,
    children: [
      Icon(icon, size: 20, color: context.colors.onSurfaceVariant),
      Expanded(child: Text(context.tr(label), style: context.text.bodyMedium)),
      Text('$count', style: context.text.titleMedium),
    ],
  );
}
