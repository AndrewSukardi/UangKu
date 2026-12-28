import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/widgets/picker_sheet.dart';
import 'package:UangKu/core/assets/profile_avatars.dart';
import 'package:UangKu/core/providers/app_preferences.dart';
import 'package:UangKu/core/providers/database_providers.dart';
import 'package:UangKu/core/providers/profile_providers.dart';
import 'package:UangKu/features/page/recurring_page.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/app_field.dart';
import 'package:UangKu/widgets/app_snack_bar.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/preference_panel.dart';
import 'package:UangKu/widgets/profile_avatar.dart';
import 'package:UangKu/widgets/picker_sheet_header.dart';

import 'currency_page.dart';
import 'backup_page.dart';
import 'export_page.dart';
import 'launcher_icon_setting.dart';
import 'privacy_screen_setting.dart';

final _packageInfoProvider = FutureProvider.autoDispose(
  (ref) => PackageInfo.fromPlatform().timeout(const Duration(seconds: 3)),
  retry: (_, _) => null,
);

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _feedback = GlobalKey<AppSnackBarHostState>();

  Future<void> _saveSetting(String key, String value, {String? message}) async {
    try {
      await ref.read(appPreferencesProvider.notifier).set(key, value);
      if (mounted && message != null) _feedback.currentState?.show(message);
    } catch (_) {
      if (mounted) {
        _feedback.currentState?.show(
          tr('Could not save the setting.'),
          error: true,
        );
      }
    }
  }

  Future<void> _changeName() async {
    final current = ref.read(settingProvider(profileNameKey))?.trim() ?? '';
    final name = await showDialog<String>(
      context: context,
      animationStyle: AppMotion.sheet(context),
      builder: (_) => _EditNameDialog(initialName: current),
    );
    if (mounted && name != null) {
      await _saveSetting(profileNameKey, name, message: tr('Name updated.'));
    }
  }

  Future<void> _chooseAvatar(ProfilePortrait current) async {
    final picked = await showAvatarPicker(context, current);
    if (mounted && picked != null && picked != current) {
      await _saveSetting(
        profileAvatarKey,
        picked.name,
        message: tr('Avatar updated.'),
      );
    }
  }

  Widget _choice<T extends Enum>({
    required String title,
    required IconData icon,
    required String preferenceKey,
    required T selected,
    required Map<T, String> labels,
    String Function(T)? example,
  }) => PreferenceRow(
    title: title,
    leading: Icon(icon),
    value: labels[selected],
    onTap: () async {
      final picked = await showPickerSheet<T>(
        context: context,
        builder: (context) => PickerSheetBody(
          title: title,
          child: PickerChoiceList(
            itemCount: labels.length,
            itemBuilder: (context, index) {
              final option = labels.keys.elementAt(index);
              return PickerChoiceRow(
                leading: Icon(icon),
                title: Text(labels[option]!),
                detail: example == null ? null : Text(example(option)),
                selected: option == selected,
                onTap: () => Navigator.pop(context, option),
              );
            },
          ),
        ),
      );
      if (mounted && picked != null && picked != selected) {
        await _saveSetting(preferenceKey, picked.name);
      }
    },
  );

  @override
  Widget build(BuildContext context) {
    final avatar = ref.watch(profilePortraitProvider);
    final version = ref.watch(_packageInfoProvider);
    final code = ref.watch(settingProvider(defaultCurrencyKey)) ?? 'IDR';
    final currency = ref
        .watch(currenciesProvider)
        .value
        ?.where((item) => item.code == code)
        .firstOrNull;
    final rules = ref.watch(recurringRulesProvider).value;

    void open(Widget page) =>
        Navigator.of(context).push(AppRoute.slideUp<void>(page));

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Settings'))),
      body: SafeArea(
        child: AppSnackBarHost(
          key: _feedback,
          child: ListView(
            padding: AppDimensions.formHorizontalPadding.copyWith(
              top: AppDimensions.space16,
              bottom: AppDimensions.space24,
            ),
            children: [
              PreferenceHeading(context.tr('Profile')),
              const SizedBox(height: AppDimensions.space8),
              PreferencePanel(
                child: Column(
                  children: [
                    PreferenceRow(
                      leading: const ExcludeSemantics(
                        child: ProfileAvatar(size: AppDimensions.space24),
                      ),
                      title: context.tr('Change avatar'),
                      value: avatar.label,
                      onTap: () => _chooseAvatar(avatar),
                    ),
                    const Divider(height: 1),
                    PreferenceRow(
                      leading: const Icon(
                        PhosphorIconsRegular.identificationCard,
                      ),
                      title: context.tr('Change name'),
                      value: ref.watch(profileNameProvider),
                      onTap: _changeName,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppDimensions.space24),
              PreferenceHeading(context.tr('Appearance')),
              const SizedBox(height: AppDimensions.space8),
              PreferencePanel(
                child: Column(
                  children: [
                    _choice(
                      title: context.tr('Theme'),
                      icon: PhosphorIconsRegular.palette,
                      preferenceKey: appThemeModeKey,
                      selected: ref.watch(appThemeModeProvider),
                      labels: {
                        ThemeMode.system: context.tr('System'),
                        ThemeMode.light: context.tr('Light'),
                        ThemeMode.dark: context.tr('Dark'),
                      },
                    ),
                    const LauncherIconSetting(),
                    const PrivacyScreenSetting(),
                  ],
                ),
              ),
              const SizedBox(height: AppDimensions.space24),
              PreferenceHeading(context.tr('Preferences')),
              const SizedBox(height: AppDimensions.space8),
              PreferencePanel(
                child: Column(
                  children: [
                    _choice(
                      title: context.tr('Language'),
                      icon: PhosphorIconsRegular.translate,
                      preferenceKey: appLanguageKey,
                      selected: ref.watch(appLanguageProvider),
                      labels: {
                        for (final language in AppLanguage.values)
                          language: language.label,
                      },
                    ),
                    const Divider(height: 1),
                    _choice(
                      title: context.tr('Time format'),
                      icon: PhosphorIconsRegular.clock,
                      preferenceKey: timeFormatKey,
                      selected: ref.watch(timeFormatProvider),
                      labels: {
                        for (final format in AppTimeFormat.values)
                          format: format.label,
                      },
                      example: (format) =>
                          format.format(DateTime(2000, 1, 1, 14, 30)),
                    ),
                    const Divider(height: 1),
                    _choice(
                      title: context.tr('Open Wallet tab with'),
                      icon: PhosphorIconsRegular.wallet,
                      preferenceKey: walletOpeningModeKey,
                      selected: ref.watch(walletOpeningModeProvider),
                      labels: {
                        WalletOpeningMode.last: context.tr('Last wallet'),
                        WalletOpeningMode.pinned: context.tr('Pinned wallet'),
                      },
                    ),
                    const Divider(height: 1),
                    PreferenceRow(
                      title: context.tr('Currency'),
                      leading: const Icon(PhosphorIconsRegular.money),
                      value: currency == null
                          ? code
                          : '$code (${currency.symbol})',
                      onTap: () => open(const CurrencyPage()),
                    ),
                    const Divider(height: 1),
                    PreferenceRow(
                      title: context.tr('Recurring'),
                      leading: const Icon(PhosphorIconsRegular.repeat),
                      value: rules == null
                          ? null
                          : context.tr('{0} scheduled', [
                              rules.where((rule) => rule.isActive).length,
                            ]),
                      onTap: () => open(const RecurringPage()),
                    ),
                    const Divider(height: 1),
                    PreferenceRow(
                      title: context.tr('Backup & restore'),
                      leading: const Icon(PhosphorIconsRegular.cloudArrowUp),
                      onTap: () => open(const BackupPage()),
                    ),
                    const Divider(height: 1),
                    PreferenceRow(
                      title: context.tr('Export transactions'),
                      leading: const Icon(PhosphorIconsRegular.fileArrowDown),
                      value: 'PDF, CSV',
                      onTap: () => open(const ExportPage()),
                    ),
                    const Divider(height: 1),
                    PreferenceRow(
                      title: context.tr('Transfer data'),
                      leading: const Icon(PhosphorIconsRegular.qrCode),
                      onTap: () => open(const BackupPage.transfer()),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppDimensions.space24),
              PreferenceHeading(context.tr('About')),
              const SizedBox(height: AppDimensions.space8),
              PreferencePanel(
                child: PreferenceRow(
                  leading: const Icon(PhosphorIconsRegular.info),
                  title: context.tr('App version'),
                  value: version.when(
                    loading: () => context.tr('Loading…'),
                    error: (_, _) => context.tr('Version unavailable'),
                    data: (info) => info.buildNumber.isEmpty
                        ? info.version
                        : '${info.version} (${info.buildNumber})',
                  ),
                ),
              ),
            ].staggered(),
          ),
        ),
      ),
    );
  }
}

Future<ProfilePortrait?> showAvatarPicker(
  BuildContext context,
  ProfilePortrait selected,
) => showPickerSheet<ProfilePortrait>(
  context: context,
  builder: (_) => _AvatarPicker(selected: selected),
);

class _AvatarPicker extends StatelessWidget {
  const _AvatarPicker({required this.selected});

  final ProfilePortrait selected;

  @override
  Widget build(BuildContext context) => PickerSheetBody(
    title: context.tr('Choose avatar'),
    child: SingleChildScrollView(
      padding: AppDimensions.formHorizontalPadding.copyWith(
        bottom: AppDimensions.space24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = AppDimensions.space8;
              const minimumTileWidth = AppDimensions.controlHeight + 2 * gap;
              final columns =
                  constraints.maxWidth >= 3 * minimumTileWidth + 2 * gap
                  ? 3
                  : 2;
              final tileWidth =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final portrait in ProfilePortrait.values)
                    SizedBox(
                      width: tileWidth,
                      child: Center(
                        child: Semantics(
                          label: context.tr('{0} avatar', [portrait.label]),
                          selected: portrait == selected,
                          child: TextButton(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.all(gap),
                              shape: const CircleBorder(),
                              side: portrait == selected
                                  ? BorderSide(color: context.colors.primary)
                                  : BorderSide.none,
                            ),
                            onPressed: () => Navigator.pop(context, portrait),
                            child: ExcludeSemantics(
                              child: PortraitAvatar(
                                portrait: portrait,
                                size: AppDimensions.controlHeight,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ].staggered(),
              );
            },
          ),
        ],
      ),
    ),
  );
}

class _EditNameDialog extends StatefulWidget {
  const _EditNameDialog({required this.initialName});

  final String initialName;

  @override
  State<_EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<_EditNameDialog> {
  late final _name = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.tr('Change name')),
    scrollable: true,
    content: AppField.text(
      label: context.tr('Display name'),
      hint: context.tr('e.g. Raka'),
      controller: _name,
      isRequired: true,
      maxLength: 60,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.done,
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('Cancel')),
      ),
      ValueListenableBuilder(
        valueListenable: _name,
        builder: (context, value, _) {
          final name = value.text.trim();
          return FilledButton(
            onPressed: name.isEmpty ? null : () => Navigator.pop(context, name),
            child: Text(context.tr('Save')),
          );
        },
      ),
    ],
  );
}
