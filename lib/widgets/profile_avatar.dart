import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:UangKu/core/assets/profile_avatars.dart';
import 'package:UangKu/core/providers/profile_providers.dart';
import 'package:UangKu/theme/theme_extensions.dart';

class ProfileAvatar extends ConsumerWidget {
  const ProfileAvatar({
    super.key,
    this.size = AppDimensions.space32 + AppDimensions.space8,
    this.backgroundColor,
  });

  final double size;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PortraitAvatar(
    portrait: ref.watch(profilePortraitProvider),
    size: size,
    backgroundColor: backgroundColor,
  );
}

class PortraitAvatar extends StatelessWidget {
  const PortraitAvatar({
    super.key,
    required this.portrait,
    required this.size,
    this.backgroundColor,
  });

  final ProfilePortrait portrait;
  final double size;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: context.tr('{0} avatar', [portrait.label]),
    child: SizedBox.square(
      dimension: size,
      child: ClipOval(
        child: ColoredBox(
          color: backgroundColor ?? context.colors.primaryContainer,
          child: Image.asset(
            portrait.assetPath,
            cacheWidth: AppDimensions.controlHeight.toInt() * 4,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
          ),
        ),
      ),
    ),
  );
}
