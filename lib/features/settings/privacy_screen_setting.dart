import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/services/app_appearance.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/app_snack_bar.dart';

class PrivacyScreenSetting extends StatefulWidget {
  const PrivacyScreenSetting({super.key});

  @override
  State<PrivacyScreenSetting> createState() => _PrivacyScreenSettingState();
}

class _PrivacyScreenSettingState extends State<PrivacyScreenSetting> {
  bool? _enabled;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    appearanceRevision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    appearanceRevision.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    if (_saving) return;
    try {
      final value = await readPrivacyScreen();
      if (mounted && value != null) setState(() => _enabled = value);
    } catch (error) {
      debugPrint('Could not read the privacy setting: $error');
    }
  }

  Future<void> _change(bool enabled) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await setPrivacyScreen(enabled);
      if (mounted) setState(() => _enabled = enabled);
    } catch (_) {
      if (mounted) {
        AppSnackBarHost.maybeOf(
          context,
        )?.show(context.tr('Could not save the setting.'), error: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _enabled;
    if (enabled == null) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Divider(height: 1),
        SwitchListTile(
          contentPadding: AppDimensions.formHorizontalPadding,
          secondary: const Icon(PhosphorIconsRegular.eyeSlash),
          title: Text(
            context.tr('Privacy screen'),
            style: context.text.titleSmall,
          ),
          subtitle: Text(
            context.tr('Hide UangKu in recent apps'),
            style: context.text.bodySmall,
          ),
          value: enabled,
          onChanged: _saving ? null : _change,
        ),
      ],
    );
  }
}
