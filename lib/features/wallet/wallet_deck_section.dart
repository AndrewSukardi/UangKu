import 'package:flutter/material.dart';

import 'package:UangKu/theme/theme_extensions.dart';

class WalletDeckSection extends StatelessWidget {
  const WalletDeckSection({
    super.key,
    required this.child,
    this.chooserProgress = kAlwaysDismissedAnimation,
  });

  final Widget child;
  final Animation<double> chooserProgress;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppDimensions.space8),
    child: FadeTransition(
      opacity: ReverseAnimation(chooserProgress),
      child: child,
    ),
  );
}
