import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:skeletonizer/skeletonizer.dart';

import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/wallet_card.dart';

class WalletCardSkeleton extends StatelessWidget {
  const WalletCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) => WalletCardSurface(
    minHeight: WalletCardSurface.activityHeight,
    child: _WalletSkeleton(
      label: context.tr('Loading wallets'),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: AppDimensions.space8,
            children: [
              const Bone.circle(
                size: AppDimensions.space32 + AppDimensions.space8,
              ),
              Expanded(
                child: Bone.text(
                  width: AppDimensions.space32 * 3,
                  style: context.text.titleSmall,
                ),
              ),
              Bone.text(
                width: AppDimensions.space32 * 2,
                style: context.text.labelSmall,
              ),
            ],
          ),
          Bone.text(
            width: AppDimensions.space32 * 4,
            style: context.text.displaySmall,
          ),
        ],
      ),
    ),
  );
}

class WalletActivitySkeleton extends StatelessWidget {
  const WalletActivitySkeleton({super.key, this.seriesCount = 2});

  final int seriesCount;

  @override
  Widget build(BuildContext context) => _WalletSkeleton(
    label: context.tr('Loading activity'),
    child: Row(
      spacing: AppDimensions.space16,
      children: List.generate(
        seriesCount,
        (_) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Bone(
                width: double.infinity,
                height: AppDimensions.space32,
                uniRadius: AppDimensions.space8,
              ),
              const SizedBox(height: AppDimensions.space4),
              Bone.text(
                width: AppDimensions.space32 * 2,
                style: context.text.labelSmall,
              ),
              Bone.text(
                width: AppDimensions.space32 * 2,
                style: context.text.titleSmall,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class WalletHistoryLoading extends StatelessWidget {
  const WalletHistoryLoading({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: AppDimensions.space24),
    child: Center(
      child: SizedBox.square(
        dimension: AppDimensions.space24,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          semanticsLabel: context.tr('Loading transactions'),
        ),
      ),
    ),
  );
}

class _WalletSkeleton extends StatelessWidget {
  const _WalletSkeleton({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    liveRegion: true,
    excludeSemantics: true,
    child: Skeletonizer.zone(
      effect: SolidColorEffect(color: context.colors.outlineVariant),
      child: child,
    ),
  );
}
