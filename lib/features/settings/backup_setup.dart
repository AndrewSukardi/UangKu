import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/services/backup/drive_backups.dart';
import 'package:UangKu/theme/theme_extensions.dart';

typedef DriveSelection = ({DriveBackups drive, DriveBackup? backup});

Future<DriveSelection?> showDriveSetup(
  BuildContext context, {
  required Future<DriveBackups?> Function() connect,
  required bool restore,
}) async {
  final result = await showDialog<AsyncValue<DriveSelection>>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _DriveSetup(connect: connect, restore: restore),
  );
  if (result is AsyncError<DriveSelection>) {
    Error.throwWithStackTrace(result.error, result.stackTrace);
  }
  return result?.value;
}

class _DriveSetup extends StatefulWidget {
  const _DriveSetup({required this.connect, required this.restore});
  final Future<DriveBackups?> Function() connect;
  final bool restore;

  @override
  State<_DriveSetup> createState() => _DriveSetupState();
}

class _DriveSetupState extends State<_DriveSetup> {
  DriveBackups? _drive;
  DriveBackup? _existing;
  bool _ready = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _connect());
  }

  Future<void> _connect() async {
    if (!mounted || _finished) return;
    try {
      final drive = await widget.connect();
      if (!mounted || _finished) {
        drive?.close();
        return;
      }
      if (drive == null) return _cancel();
      _drive = drive;
      _existing = await drive.latest();
      if (!mounted || _finished) return;
      if (widget.restore) {
        _continue();
      } else {
        setState(() => _ready = true);
      }
    } catch (error, stack) {
      if (!mounted || _finished) return;
      _close();
      Navigator.pop(context, AsyncError<DriveSelection>(error, stack));
    }
  }

  void _close() {
    _finished = true;
    _drive?.close();
    _drive = null;
  }

  void _cancel() {
    if (_finished) return;
    _close();
    Navigator.pop(context);
  }

  void _continue() {
    if (_finished) return;
    final selection = (drive: _drive!, backup: _existing);
    // The calling page owns the client until the save or restore is finished.
    _finished = true;
    _drive = null;
    Navigator.pop(context, AsyncData<DriveSelection>(selection));
  }

  @override
  void dispose() {
    _close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final success = context.extra.success;
    return PopScope<AsyncValue<DriveSelection>>(
      onPopInvokedWithResult: (popped, _) {
        if (popped) _close();
      },
      child: _BackupModal(
        children: [
          if (!_ready) ...[
            const SizedBox(height: 6),
            Center(
              child: SizedBox.square(
                dimension: 52,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: CircularProgressIndicator(
                        strokeWidth: 3.5,
                        strokeCap: StrokeCap.round,
                        backgroundColor: colors.primaryContainer,
                      ),
                    ),
                    Icon(
                      PhosphorIconsRegular.userSwitch,
                      size: 20,
                      color: colors.onSurface,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            Semantics(
              liveRegion: true,
              child: Text(
                context.tr(
                  widget.restore
                      ? 'Checking Google Drive…'
                      : 'Setting up cloud storage…',
                ),
                textAlign: TextAlign.center,
                style: context.text.titleLarge,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              context.tr(
                'Connecting to Google Drive and checking your backup folder. Please wait a moment.',
              ),
              textAlign: TextAlign.center,
              style: context.text.bodyMedium,
            ),
            const SizedBox(height: 20),
            FilledButton.tonal(
              style: FilledButton.styleFrom(
                backgroundColor: colors.surfaceContainerLow,
                foregroundColor: colors.onSurface,
              ),
              onPressed: _cancel,
              child: Text(context.tr('Cancel')),
            ),
            const SizedBox(height: 14),
          ] else ...[
            Row(
              spacing: 12,
              children: [
                CircleAvatar(
                  backgroundColor: success.container,
                  foregroundColor: success.onContainer,
                  child: const Icon(PhosphorIconsFill.cloudCheck, size: 20),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        context.tr('Cloud storage ready'),
                        style: context.text.titleLarge,
                      ),
                      Text(
                        'Google Drive · ${_drive?.email ?? ''}',
                        style: context.text.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16),
              ),
              padding: const EdgeInsets.all(14),
              child: Column(
                spacing: 12,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: Text(
                          context.tr('Destination'),
                          style: context.text.labelSmall,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          context.tr('UangKu Backups'),
                          textAlign: TextAlign.end,
                          style: context.text.labelMedium,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 1),
                  Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: Text(
                          context.tr('Auto-discovery'),
                          style: context.text.labelSmall,
                        ),
                      ),
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: success.container,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              child: Text(
                                context.tr('Enabled'),
                                style: context.text.labelSmall?.copyWith(
                                  color: success.onContainer,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_existing != null) ...[
              Text(
                context.tr(
                  'This will replace the UangKu backup in Google Drive for {0}.',
                  [_drive!.email],
                ),
                textAlign: TextAlign.center,
                style: context.text.bodySmall?.copyWith(color: colors.error),
              ),
              const SizedBox(height: 12),
            ],
            FilledButton.icon(
              icon: const Icon(PhosphorIconsRegular.cloudArrowUp, size: 18),
              onPressed: _continue,
              label: Text(context.tr('Back up now')),
            ),
            TextButton(onPressed: _cancel, child: Text(context.tr('Done'))),
          ],
        ],
      ),
    );
  }
}

class _BackupModal extends StatelessWidget {
  const _BackupModal({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
    backgroundColor: context.glass?.overlay ?? context.colors.surface,
    shape: RoundedRectangleBorder(
      side: context.glass?.edge ?? BorderSide.none,
      borderRadius: BorderRadius.circular(24),
    ),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
      child: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}
