import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/theme/theme_extensions.dart';

class RestoreMethods extends StatelessWidget {
  const RestoreMethods({
    super.key,
    required this.onCloud,
    required this.onFile,
  });
  final VoidCallback onCloud, onFile;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.tr('Choose a restore method'),
          style: context.text.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          context.tr(
            'Restore your wallets, categories, transactions and settings from Google Drive or a backup file.',
          ),
          style: context.text.bodyMedium,
        ),
        const SizedBox(height: 24),
        for (final (title, subtitle, icon, background, action) in [
          (
            'Restore from Google Drive',
            'Find your latest backup automatically',
            PhosphorIconsRegular.cloudArrowDown,
            colors.primaryContainer,
            onCloud,
          ),
          (
            'Upload backup file',
            'Choose a .uangku file from Files',
            PhosphorIconsRegular.fileArrowUp,
            colors.surfaceContainer,
            onFile,
          ),
        ]) ...[
          RaisedSurface(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: colors.outlineVariant, width: 0.6),
            ),
            child: InkWell(
              onTap: action,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  spacing: 12,
                  children: [
                    CircleAvatar(
                      radius: 21,
                      backgroundColor: background,
                      foregroundColor: colors.onSurface,
                      child: Icon(icon, size: 20),
                    ),
                    Expanded(
                      child: Column(
                        spacing: 4,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr(title),
                            style: context.text.titleSmall,
                          ),
                          Text(
                            context.tr(subtitle),
                            style: context.text.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      PhosphorIconsRegular.caretRight,
                      size: 18,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        const SizedBox(height: 8),
        _Inset(
          child: Row(
            spacing: 10,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                PhosphorIconsRegular.info,
                size: 18,
                color: context.extra.primaryAction,
              ),
              Expanded(
                child: Text(
                  context.tr(
                    'You can preview the backup before anything on this phone is replaced.',
                  ),
                  style: context.text.bodyMedium,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class BackupPreview extends ConsumerWidget {
  const BackupPreview({
    super.key,
    required this.source,
    required this.modified,
    required this.size,
    required this.cloud,
  });
  final String source;
  final DateTime? modified;
  final int size;
  final bool cloud;

  String get _size {
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KB';
    return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final success = context.extra.success;
    final time = ref.watch(timeFormatProvider);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(
        side: context.glass?.edge ?? BorderSide.none,
        borderRadius: BorderRadius.circular(24),
      ),
      backgroundColor: context.glass?.overlay ?? context.colors.surface,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
        child: SizedBox(
          width: 340,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                spacing: 12,
                children: [
                  CircleAvatar(
                    backgroundColor: success.container,
                    foregroundColor: success.onContainer,
                    child: Icon(
                      cloud
                          ? PhosphorIconsFill.cloudCheck
                          : PhosphorIconsFill.file,
                      size: 20,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(
                          context.tr('Backup found'),
                          style: context.text.titleLarge,
                        ),
                        Text(
                          context.tr('Ready to restore to this phone'),
                          style: context.text.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _Inset(
                child: Column(
                  spacing: 10,
                  children: [
                    _detail(context, 'Source', source),
                    if (modified case final date?) ...[
                      const Divider(height: 1),
                      _detail(
                        context,
                        cloud ? 'Last backup' : 'Last modified',
                        time.dateAndTime(date),
                      ),
                    ],
                    const Divider(height: 1),
                    _detail(context, 'Backup size', _size),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => Navigator.pop(context, true),
                icon: const Icon(
                  PhosphorIconsRegular.clockCounterClockwise,
                  size: 18,
                ),
                label: Text(
                  context.tr('Restore backup'),
                  textAlign: TextAlign.center,
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(context.tr('Skip for now')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detail(BuildContext context, String label, String value) => Row(
    spacing: 10,
    children: [
      Expanded(
        flex: 2,
        child: Text(context.tr(label), style: context.text.labelSmall),
      ),
      Expanded(
        flex: 3,
        child: Text(
          value,
          textAlign: TextAlign.end,
          style: context.text.labelMedium,
        ),
      ),
    ],
  );
}

class _Inset extends StatelessWidget {
  const _Inset({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: context.colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
    ),
    padding: const EdgeInsets.all(14),
    child: child,
  );
}
