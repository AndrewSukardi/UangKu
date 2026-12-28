import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/local_day.dart';
import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/services/app_appearance.dart';
import 'package:UangKu/theme/theme_extensions.dart';

// A saved date survives an app restart. Only claim the snapshot is current
// while we have observed its entire lifetime, including time in the picker.
final currentBackupsProvider = NotifierProvider<CurrentBackups, Set<String>>(
  CurrentBackups.new,
);

class CurrentBackups extends Notifier<Set<String>> {
  int _revision = 0;
  int get revision => _revision;

  @override
  Set<String> build() {
    final subscription = ref
        .watch(appDatabaseProvider)
        .tableUpdates()
        .listen((_) => _changed());
    ref.onDispose(subscription.cancel);
    appearanceRevision.addListener(_changed);
    ref.onDispose(() => appearanceRevision.removeListener(_changed));
    ref.listen(appPreferencesProvider, (before, after) {
      if (portablePreferenceKeys.any((key) => before?[key] != after[key])) {
        _changed();
      }
    });
    return const {};
  }

  void _changed() {
    _revision++;
    if (state.isNotEmpty) state = const {};
  }

  void saved(String key, int revision) {
    if (revision == _revision) state = {...state, key};
  }
}

String backupDateLabel(
  BuildContext context,
  DateTime date,
  DateTime today,
  AppTimeFormat format,
) {
  if (DateUtils.isSameDay(date, today)) {
    return context.tr('Today, {0}', [format.format(date)]);
  }
  if (DateUtils.isSameDay(date, DateUtils.addDaysToDate(today, -1))) {
    return context.tr('Yesterday, {0}', [format.format(date)]);
  }
  return format.dateAndTime(date);
}

class BackupOverview extends StatelessWidget {
  const BackupOverview({
    super.key,
    required this.onSave,
    required this.onRestore,
  });

  final Future<bool> Function(bool, String?) onSave;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppDimensions.space8,
        children: [
          Text(context.tr('BACK UP YOUR DATA'), style: context.text.labelSmall),
          Text(context.tr('Data & settings'), style: context.text.bodySmall),
        ],
      ),
      const SizedBox(height: 12),
      _BackupCard(cloud: false, onSave: onSave),
      const SizedBox(height: AppDimensions.space16),
      _BackupCard(cloud: true, onSave: onSave),
      const SizedBox(height: AppDimensions.space24),
      Text(context.tr('RESTORE'), style: context.text.labelSmall),
      const SizedBox(height: 12),
      _Panel(
        child: InkWell(
          onTap: onRestore,
          child: Padding(
            padding: const EdgeInsets.all(AppDimensions.space16),
            child: Row(
              spacing: 12,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: context.colors.surfaceContainer,
                  foregroundColor: context.colors.onSurface,
                  child: const Icon(PhosphorIconsRegular.clockCounterClockwise),
                ),
                Expanded(
                  child: _Description(
                    title: context.tr('Restore backup'),
                    detail: context.tr('Google Drive or a backup file'),
                  ),
                ),
                Icon(
                  PhosphorIconsRegular.caretRight,
                  color: context.colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => RaisedSurface(
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: context.colors.outlineVariant, width: 0.6),
    ),
    child: child,
  );
}

class _Description extends StatelessWidget {
  const _Description({required this.title, required this.detail, this.badge});
  final Widget? badge;
  final String title, detail;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 2,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppDimensions.space8,
        runSpacing: AppDimensions.space4,
        children: [
          Text(title, style: context.text.titleSmall),
          ?badge,
        ],
      ),
      Text(
        detail,
        style: context.text.bodyMedium?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
    ],
  );
}

class _BackupCard extends ConsumerStatefulWidget {
  const _BackupCard({required this.cloud, required this.onSave});
  final bool cloud;
  final Future<bool> Function(bool, String?) onSave;
  @override
  ConsumerState<_BackupCard> createState() => _BackupCardState();
}

class _BackupCardState extends ConsumerState<_BackupCard> {
  bool _locked = true, _submitted = false;
  String _password = '', _confirm = '';
  int _generation = 0;

  void _reset(bool locked) => setState(() {
    _generation++;
    _locked = locked;
    _submitted = false;
    _password = _confirm = '';
  });

  Future<void> _save() async {
    if (_locked && (_password.trim().length < 8 || _confirm != _password)) {
      setState(() => _submitted = true);
      return;
    }
    FocusScope.of(context).unfocus();
    final saved = await widget.onSave(widget.cloud, _locked ? _password : null);
    if (mounted && saved) _reset(_locked);
  }

  @override
  Widget build(BuildContext context) {
    final cloud = widget.cloud;
    final key = cloud ? cloudBackupKey : localBackupKey;
    final saved = ref.watch(settingProvider(key))?.split('|');
    // A manual export in another provider cannot be discovered by Drive.
    final record = cloud && saved?.last != 'Google Drive' ? null : saved;
    final date = DateTime.tryParse(record?.first ?? '')?.toLocal();
    final destination = record?.last;
    final today = ref.watch(localDayProvider);
    final format = ref.watch(timeFormatProvider);
    final current =
        date != null && ref.watch(currentBackupsProvider).contains(key);
    final colors = context.colors;
    final detail = date == null
        ? (cloud
              ? 'Google Drive · ${context.tr('Not set')}'
              : context.tr('No backup yet'))
        : [
            if (destination != null)
              destination == 'local'
                  ? context.tr('On my phone')
                  : context.tr(destination),
            backupDateLabel(context, date, today, format),
          ].join(' · ');
    final (label, background, foreground) = switch (date) {
      null => ('Not set', colors.surfaceContainer, colors.onSurface),
      _ when current => (
        'Up to date',
        context.extra.success.container,
        context.extra.success.onContainer,
      ),
      _ => ('Saved', colors.primaryContainer, colors.onPrimaryContainer),
    };
    final badge = DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppDimensions.controlRadius,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          context.tr(label),
          textAlign: TextAlign.center,
          style: context.text.labelSmall?.copyWith(color: foreground),
        ),
      ),
    );
    return _Panel(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.space16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppDimensions.space16,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  child: Icon(
                    cloud
                        ? PhosphorIconsRegular.cloudArrowUp
                        : PhosphorIconsRegular.deviceMobile,
                  ),
                ),
                Expanded(
                  child: _Description(
                    title: context.tr(cloud ? 'Cloud backup' : 'Local backup'),
                    detail: detail,
                    badge: badge,
                  ),
                ),
              ],
            ),
            Container(
              key: ValueKey(_generation),
              padding: const EdgeInsets.fromLTRB(12, 4, 10, 10),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      Icon(
                        _locked
                            ? PhosphorIconsRegular.lockKey
                            : PhosphorIconsRegular.lockKeyOpen,
                        size: 18,
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.tr('Lock backup'),
                              style: context.text.labelLarge,
                            ),
                            Text(
                              context.tr('Protect file with password'),
                              style: context.text.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Switch.adaptive(value: _locked, onChanged: _reset),
                    ],
                  ),
                  if (_locked) ...[
                    const SizedBox(height: 6),
                    BackupPasswordField(
                      onChanged: (value) => setState(() {
                        _password = value;
                        if (value.isEmpty) _confirm = '';
                      }),
                      error: _submitted && _password.trim().length < 8
                          ? context.tr(
                              'Use at least 8 characters. You will need this password to restore the file.',
                            )
                          : null,
                    ),
                    if (_password.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      BackupPasswordField(
                        confirmation: true,
                        onChanged: (value) => setState(() => _confirm = value),
                        error:
                            (_submitted || _confirm.isNotEmpty) &&
                                _password != _confirm
                            ? context.tr('Passwords do not match.')
                            : null,
                      ),
                    ],
                  ] else
                    Text(
                      context.tr(
                        'A password encrypts your backup. Without one, anyone with the file can read your financial data.',
                      ),
                      style: context.text.bodySmall,
                    ),
                ],
              ),
            ),
            if (!cloud && Theme.of(context).platform == TargetPlatform.iOS)
              Text(
                context.tr('Select On My iPhone in Files.'),
                style: context.text.bodySmall,
              ),
            FilledButton.icon(
              onPressed: _save,
              icon: Icon(
                cloud
                    ? PhosphorIconsRegular.cloudArrowUp
                    : _locked
                    ? PhosphorIconsRegular.lockKey
                    : PhosphorIconsRegular.downloadSimple,
              ),
              label: Text(
                context.tr(
                  cloud
                      ? 'Save to Google Drive'
                      : _locked
                      ? 'Save locked backup'
                      : 'Save to phone',
                ),
                textAlign: TextAlign.center,
              ),
              style: FilledButton.styleFrom(
                backgroundColor: cloud
                    ? colors.primaryContainer
                    : colors.primary,
                foregroundColor: cloud
                    ? colors.onPrimaryContainer
                    : colors.onPrimary,
                elevation: 0,
                iconSize: 18,
                minimumSize: const Size(0, AppDimensions.touchTarget),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppDimensions.space16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BackupPasswordField extends StatefulWidget {
  const BackupPasswordField({
    super.key,
    required this.onChanged,
    this.autofocus = false,
    this.confirmation = false,
    this.error,
  });
  final ValueChanged<String> onChanged;
  final bool confirmation, autofocus;
  final String? error;
  @override
  State<BackupPasswordField> createState() => _BackupPasswordFieldState();
}

class _BackupPasswordFieldState extends State<BackupPasswordField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) => TextField(
    autofocus: widget.autofocus,
    obscureText: !_visible,
    autocorrect: false,
    enableSuggestions: false,
    enableIMEPersonalizedLearning: false,
    textInputAction: widget.confirmation || widget.autofocus
        ? TextInputAction.done
        : TextInputAction.next,
    keyboardType: TextInputType.visiblePassword,
    onChanged: widget.onChanged,
    decoration: InputDecoration(
      filled: true,
      fillColor: context.colors.surface,
      isDense: true,
      errorMaxLines: 3,
      hintText: context.tr(
        widget.confirmation ? 'Confirm password' : 'Enter backup password',
      ),
      errorText: widget.error,
      suffixIcon: IconButton(
        icon: Icon(
          _visible ? PhosphorIconsRegular.eyeSlash : PhosphorIconsRegular.eye,
        ),
        tooltip: context.tr(
          widget.confirmation
              ? (_visible
                    ? 'Hide confirmation password'
                    : 'Show confirmation password')
              : (_visible ? 'Hide password' : 'Show password'),
        ),
        onPressed: () => setState(() => _visible = !_visible),
      ),
    ),
  );
}
