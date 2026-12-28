import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/widgets/reveal.dart';
import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/services/app_appearance.dart';
import 'package:UangKu/theme/app_dimensions.dart';
import 'package:UangKu/widgets/app_snack_bar.dart';
import 'package:UangKu/widgets/preference_panel.dart';
import 'package:UangKu/widgets/picker_choice_row.dart';
import 'package:UangKu/widgets/picker_sheet_header.dart';

final _launcherIconProvider = FutureProvider.autoDispose<LauncherIcon?>((ref) {
  appearanceRevision.addListener(ref.invalidateSelf);
  ref.onDispose(() => appearanceRevision.removeListener(ref.invalidateSelf));
  return readLauncherIcon();
}, retry: (_, _) => null);

class LauncherIconSetting extends ConsumerStatefulWidget {
  const LauncherIconSetting({super.key});

  @override
  ConsumerState<LauncherIconSetting> createState() =>
      _LauncherIconSettingState();
}

class _LauncherIconSettingState extends ConsumerState<LauncherIconSetting> {
  bool _applying = false;

  Future<void> _choose(LauncherIcon current) async {
    var preview = current;
    final picked = await showDialog<LauncherIcon>(
      context: context,
      animationStyle: AppMotion.sheet(context),
      builder: (context) => StatefulBuilder(
        builder: (context, setPreviewState) => AlertDialog(
          title: Row(
            children: [
              Expanded(child: Text(context.tr('App icon'))),
              PickerCloseButton(),
            ],
          ),
          scrollable: true,
          contentPadding: AppDimensions.dialogHorizontalPadding.copyWith(
            top: AppDimensions.space8,
            bottom: AppDimensions.space8,
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: AppDimensions.space8,
            children: [
              for (final icon in LauncherIcon.values)
                PickerChoiceRow(
                  selected: preview == icon,
                  leading: _IconPreview(icon),
                  title: Text(icon.label),
                  onTap: () => setPreviewState(() => preview = icon),
                ),
            ].staggered(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.tr('Cancel')),
            ),
            FilledButton(
              onPressed: preview == current
                  ? null
                  : () => Navigator.pop(context, preview),
              child: Text(context.tr('Apply')),
            ),
          ],
        ),
      ),
    );
    if (!mounted || picked == null) return;

    setState(() => _applying = true);
    try {
      await setLauncherIcon(picked);
    } catch (_) {
      if (mounted) {
        AppSnackBarHost.maybeOf(
          context,
        )?.show(tr('Could not change the app icon.'), error: true);
      }
    } finally {
      if (mounted) {
        setState(() => _applying = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final icon = ref.watch(_launcherIconProvider);
    final value = icon.value;
    if (value == null) return const SizedBox.shrink();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Divider(height: 1),
        PreferenceRow(
          leading: const Icon(PhosphorIconsRegular.appWindow),
          title: context.tr('App icon'),
          value: value.label,
          onTap: _applying || icon.isLoading ? null : () => _choose(value),
        ),
      ],
    );
  }
}

class _IconPreview extends StatelessWidget {
  const _IconPreview(this.style);

  final LauncherIcon style;

  @override
  Widget build(BuildContext context) {
    const size = 44.0;
    return ClipRRect(
      borderRadius: const BorderRadius.all(Radius.circular(11)),
      child: SizedBox.square(
        dimension: size,
        child: ColoredBox(
          color: style.background,
          child: style == LauncherIcon.aqua
              ? Image.asset('assets/images/icon_preview.png', cacheWidth: 132)
              : OverflowBox(
                  minWidth: size * 1.55,
                  maxWidth: size * 1.55,
                  minHeight: size * 1.55,
                  maxHeight: size * 1.55,
                  child: Image.asset(
                    'assets/images/logo_resize.png',
                    cacheWidth: 216,
                  ),
                ),
        ),
      ),
    );
  }
}
