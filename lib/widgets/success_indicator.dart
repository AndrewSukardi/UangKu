import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/theme/theme_extensions.dart';

class SuccessIndicator extends StatelessWidget {
  const SuccessIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    final success = context.extra.success;
    final badge = Container(
      width: 112,
      height: 112,
      decoration: BoxDecoration(
        color: success.container,
        shape: BoxShape.circle,
      ),
      child: Icon(
        PhosphorIconsBold.checkCircle,
        color: success.onContainer,
        size: 56,
      ),
    );
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: 144,
        child: MediaQuery.disableAnimationsOf(context)
            ? Center(child: badge)
            : Lottie.asset(
                'assets/lottie/success.lottie',
                decoder: LottieComposition.decodeZip,
                repeat: false,
                errorBuilder: (_, _, _) => Center(child: badge),
              ),
      ),
    );
  }
}
