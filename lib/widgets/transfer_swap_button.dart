import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/theme/app_theme.dart';

class TransferSwapButton extends StatefulWidget {
  final bool enabled;
  final VoidCallback onTap;

  const TransferSwapButton({
    super.key,
    required this.enabled,
    required this.onTap,
  });

  @override
  State<TransferSwapButton> createState() => _TransferSwapButtonState();
}

class _TransferSwapButtonState extends State<TransferSwapButton> {
  double _turns = 0; // grows by 0.5 per tap, so it always spins forward

  void _handleTap() {
    HapticFeedback.selectionClick();
    setState(() => _turns += 0.5);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: IconButton(
        tooltip: context.tr('Swap wallets'),
        style: AppTheme.secondaryIconButton,
        onPressed: widget.enabled ? _handleTap : null,
        icon: AnimatedRotation(
          turns: _turns,
          duration: AppMotion.transitionFor(context),
          curve: Curves.easeOutCubic,
          child: const Icon(PhosphorIconsBold.arrowsDownUp),
        ),
      ),
    );
  }
}
