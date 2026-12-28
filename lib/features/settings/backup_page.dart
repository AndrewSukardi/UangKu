import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/services/backup/backup_cipher.dart';
import 'package:UangKu/services/backup/backup_data.dart';
import 'package:UangKu/services/backup/drive_backups.dart';
import 'package:UangKu/services/backup/phone_transfer.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/preference_panel.dart';

import 'backup_dialog.dart';
import 'backup_overview.dart';
import 'backup_setup.dart';
import 'restore_widgets.dart';

enum _Mode { backups, transfer, restore, receive }

class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key}) : _mode = _Mode.backups, allowMerge = true;
  const BackupPage.transfer({super.key})
    : _mode = _Mode.transfer,
      allowMerge = true;
  const BackupPage.restore({super.key, this.allowMerge = false})
    : _mode = _Mode.restore;
  const BackupPage.receive({super.key})
    : _mode = _Mode.receive,
      allowMerge = false;
  final _Mode _mode;
  final bool allowMerge;

  @override
  ConsumerState<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends ConsumerState<BackupPage> {
  bool _working = false;
  PhoneTransfer? _sender;
  String? _message;
  bool _error = false;

  @override
  void dispose() {
    _sender?.close();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_working || _sender != null) return;
    setState(() {
      _working = true;
      _message = null;
      _error = false;
    });
    try {
      await task();
    } catch (error) {
      if (!mounted) return;
      _error = true;
      _message = backupError(context, error);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<DriveSelection?> _drive({required bool restore}) => showDriveSetup(
    context,
    connect: ref.read(connectDriveProvider),
    restore: restore,
  );

  Future<bool> _save(bool cloud, String? password) async {
    var saved = false;
    await _run(() async {
      final target = cloud ? await _drive(restore: false) : null;
      try {
        if (!mounted || (cloud && target == null)) return;
        saved =
            await showDialog<bool>(
              context: context,
              barrierDismissible: false,
              builder: (_) =>
                  BackupDialog.save(password: password, target: target),
            ) ==
            true;
      } finally {
        target?.drive.close();
      }
    });
    return saved;
  }

  Future<void> _send() async {
    final data = await BackupData.capture(
      ref.read(appDatabaseProvider),
      ref.read(appPreferencesProvider.notifier),
    );
    final sender = await PhoneTransfer.start(data);
    if (!mounted) {
      sender.close();
      return;
    }
    setState(() {
      _sender = sender;
      _working = false;
    });
    final sent = await sender.sent;
    if (!mounted) return;
    _sender = null;
    _message = context.tr(
      sent
          ? 'Data sent. Finish restoring on the other phone.'
          : 'Transfer ended. Generate a new code to try again.',
    );
  }

  Future<void> _scan() async {
    final code = await Navigator.push(
      context,
      AppRoute.slideUp<String>(const _Scanner()),
    );
    if (!mounted || code == null) return;
    await _restore(() => PhoneTransfer.receive(code));
  }

  Future<void> _open() async {
    final file = await backupFiles.invokeMapMethod<String, dynamic>('open');
    if (!mounted || file == null) return;
    final bytes = file['bytes'] as Uint8List;
    final locked = BackupFile.isLocked(bytes);
    final modified = file['modified'] as int?;
    await _preview(
      source: file['name'] as String? ?? context.tr('Backup file'),
      modified: modified == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(modified),
      size: bytes.length,
      locked: locked,
      read: () async => bytes,
    );
  }

  Future<void> _cloud() async {
    while (mounted) {
      final selection = await _drive(restore: true);
      if (selection == null) return;
      final (:drive, :backup) = selection;
      try {
        if (!mounted) return;
        if (backup != null) {
          await _preview(
            source: 'Google Drive · ${drive.email}',
            modified: backup.modified,
            size: backup.size,
            locked: backup.locked,
            read: () => drive.download(backup),
            cloud: true,
          );
          return;
        }
        final retry = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(context.tr('No backup found')),
            scrollable: true,
            content: Text(
              context.tr(
                'No UangKu backup was found for {0}. For a manual export, choose Upload backup file.',
                [drive.email],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(context.tr('Cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(context.tr('Try another account')),
              ),
            ],
          ),
        );
        if (retry != true) return;
      } finally {
        drive.close();
      }
    }
  }

  Future<void> _preview({
    required String source,
    required DateTime? modified,
    required int size,
    required bool locked,
    required Future<Uint8List> Function() read,
    bool cloud = false,
  }) async {
    if (size > maxBackupBytes) {
      throw StateError('Backup exceeds the 32 MB limit.');
    }
    final proceed = await showDialog<bool>(
      context: context,
      builder: (_) => BackupPreview(
        source: source,
        modified: modified,
        size: size,
        cloud: cloud,
      ),
    );
    if (!mounted || proceed != true) return;
    final password = locked
        ? await showDialog<String>(
            context: context,
            builder: (_) => const _PasswordDialog(),
          )
        : null;
    if (!mounted || (locked && password == null)) return;
    await _restore(() async => BackupFile.open(await read(), password));
  }

  Future<void> _restore(Future<Uint8List> Function() read) async {
    final restored = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          BackupDialog.restore(read: read, allowMerge: widget.allowMerge),
    );
    if (restored != true || !mounted) return;
    final router = GoRouter.maybeOf(context);
    Navigator.of(context).popUntil((route) => route.isFirst);
    router?.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final mode = widget._mode;
    final sender = _sender;
    return PopScope(
      canPop: !_working,
      child: Scaffold(
        appBar: AppBar(
          leading: mode == _Mode.restore ? const CloseButton() : null,
          centerTitle: true,
          shape: mode == _Mode.backups
              ? Border(
                  bottom: BorderSide(
                    color: context.colors.outlineVariant,
                    width: 0.6,
                  ),
                )
              : null,
          titleTextStyle: context.pageTitleStyle,
          title: Text(
            context.tr(switch (mode) {
              _Mode.backups => 'Backup & restore',
              _Mode.restore => 'Restore from backup',
              _Mode.receive => 'Receive via QR',
              _Mode.transfer => 'Transfer data',
            }),
          ),
        ),
        body: SafeArea(
          child: AbsorbPointer(
            absorbing: _working,
            child: ListView(
              padding: AppDimensions.formHorizontalPadding.copyWith(
                top: mode == _Mode.backups
                    ? AppDimensions.space24
                    : AppDimensions.space16,
                bottom: AppDimensions.space24,
              ),
              children: [
                if (_working &&
                    (mode == _Mode.receive || mode == _Mode.transfer) &&
                    ModalRoute.isCurrentOf(context) == true)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: LinearProgressIndicator(),
                  ),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(
                      _message!,
                      style: context.text.bodyMedium?.copyWith(
                        color: _error
                            ? context.colors.error
                            : context.colors.onSurface,
                      ),
                    ),
                  ),
                if (mode == _Mode.backups)
                  BackupOverview(
                    onSave: _save,
                    onRestore: () => Navigator.of(context).push(
                      AppRoute.slideUp<void>(
                        const BackupPage.restore(allowMerge: true),
                      ),
                    ),
                  )
                else if (mode == _Mode.restore)
                  RestoreMethods(
                    onCloud: () => _run(_cloud),
                    onFile: () => _run(_open),
                  )
                else ...[
                  Text(
                    context.tr(
                      'Connect both phones to the same Wi-Fi. Keep this screen open during transfer.',
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (sender != null)
                    PreferencePanel(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          spacing: 16,
                          children: [
                            Text(
                              context.tr('Scan with your new phone'),
                              style: context.text.titleMedium,
                            ),
                            QrImageView(
                              data: sender.code,
                              size: 260,
                              padding: const EdgeInsets.all(24),
                              backgroundColor: Colors.white,
                            ),
                            Text(
                              context.tr(
                                'Anyone who scans this code can receive your data. It expires in 2 minutes.',
                              ),
                              textAlign: TextAlign.center,
                            ),
                            OutlinedButton(
                              onPressed: () => sender.close(),
                              child: Text(context.tr('Cancel')),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    PreferencePanel(
                      child: Column(
                        children: [
                          if (mode == _Mode.transfer) ...[
                            PreferenceRow(
                              title: context.tr('Show QR code'),
                              leading: const Icon(PhosphorIconsRegular.qrCode),
                              onTap: () => _run(_send),
                            ),
                            const Divider(height: 1),
                          ],
                          PreferenceRow(
                            title: context.tr('Scan QR code'),
                            leading: const Icon(PhosphorIconsRegular.scan),
                            onTap: () => _run(_scan),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Scanner extends StatefulWidget {
  const _Scanner();
  @override
  State<_Scanner> createState() => _ScannerState();
}

class _ScannerState extends State<_Scanner> {
  bool _scanned = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      centerTitle: true,
      titleTextStyle: context.pageTitleStyle,
      title: Text(context.tr('Scan QR code')),
    ),
    body: MobileScanner(
      errorBuilder: (context, error) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            context.tr(
              'Camera unavailable. Allow camera access in Settings and try again.',
            ),
          ),
        ),
      ),
      onDetect: (capture) {
        final code = capture.barcodes
            .where((b) => b.format == BarcodeFormat.qrCode)
            .firstOrNull
            ?.rawValue;
        if (_scanned ||
            code == null ||
            !mounted ||
            ModalRoute.of(context)?.isCurrent != true) {
          return;
        }
        _scanned = true;
        Navigator.pop(context, code);
      },
    ),
  );
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();
  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  String _password = '';

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
    title: Text(context.tr('Backup password')),
    scrollable: true,
    content: BackupPasswordField(
      autofocus: true,
      onChanged: (value) => setState(() => _password = value),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('Cancel')),
      ),
      FilledButton(
        onPressed: _password.isEmpty
            ? null
            : () => Navigator.pop(context, _password),
        child: Text(context.tr('Continue')),
      ),
    ],
  );
}
