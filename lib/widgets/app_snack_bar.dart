import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/theme/theme_extensions.dart';

/// Place this around the content immediately below a screen's header.
class AppSnackBarHost extends StatefulWidget {
  const AppSnackBarHost({super.key, required this.child, this.inline = false});

  final Widget child;

  /// Reserve space above the content and offer a close button.
  final bool inline;

  static AppSnackBarHostState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<AppSnackBarHostState>();

  @override
  State<AppSnackBarHost> createState() => AppSnackBarHostState();
}

class AppSnackBarHostState extends State<AppSnackBarHost> {
  Timer? _timer;
  ({String text, bool error})? _message;

  void show(String text, {bool error = false}) {
    if (!mounted) return;
    _timer?.cancel();
    setState(() => _message = (text: text, error: error));
    final duration = MediaQuery.accessibleNavigationOf(context)
        ? const Duration(seconds: 8)
        : const Duration(seconds: 4);
    _timer = Timer(duration, dismiss);
  }

  void dismiss() {
    _timer?.cancel();
    if (_message != null) setState(() => _message = null);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final message = _message;
    if (widget.inline) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedSize(
            duration: AppMotion.transitionFor(context),
            alignment: Alignment.topCenter,
            child: message == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: AppDimensions.formHorizontalPadding.copyWith(
                      top: AppDimensions.space24,
                    ),
                    child: _InlineSnackBar(
                      text: message.text,
                      error: message.error,
                      onDismiss: dismiss,
                    ),
                  ),
          ),
          Expanded(child: widget.child),
        ],
      );
    }
    return Stack(
      children: [
        widget.child,
        Positioned(
          top: AppDimensions.space8,
          left: AppDimensions.space16,
          right: AppDimensions.space16,
          child: IgnorePointer(
            child: AnimatedSwitcher(
              duration: AppMotion.fastFor(context),
              child: message == null
                  ? const SizedBox.shrink()
                  : _AppSnackBar(
                      key: ValueKey(message),
                      text: message.text,
                      error: message.error,
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _InlineSnackBar extends StatelessWidget {
  const _InlineSnackBar({
    required this.text,
    required this.error,
    required this.onDismiss,
  });

  final String text;
  final bool error;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = error ? context.extra.error : context.extra.success;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Material(
        color: context.glass == null
            ? colors.container
            : colors.container.withAlpha(225),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDimensions.space16),
          side: context.glass == null
              ? BorderSide.none
              : BorderSide(color: colors.foreground.withAlpha(104)),
        ),
        child: Row(
          children: [
            const SizedBox(width: AppDimensions.space16),
            Icon(
              error
                  ? PhosphorIconsFill.warningCircle
                  : PhosphorIconsFill.checkCircle,
              color: colors.onContainer,
              size: AppDimensions.iconSize,
            ),
            const SizedBox(width: AppDimensions.space8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  text,
                  style: context.text.labelMedium?.copyWith(
                    color: colors.onContainer,
                  ),
                ),
              ),
            ),
            IconButton(
              onPressed: onDismiss,
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              icon: const Icon(PhosphorIconsRegular.x),
              iconSize: AppDimensions.space16,
              color: colors.onContainer,
            ),
          ],
        ),
      ),
    );
  }
}

class _AppSnackBar extends StatelessWidget {
  const _AppSnackBar({super.key, required this.text, required this.error});

  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final colors = error ? context.extra.error : context.extra.success;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Semantics(
          container: true,
          liveRegion: true,
          child: RaisedSurface(
            color: colors.container,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimensions.space16,
                vertical: AppDimensions.space8,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    error
                        ? PhosphorIconsRegular.warningCircle
                        : PhosphorIconsRegular.checkCircle,
                    color: colors.onContainer,
                    size: AppDimensions.iconSize,
                  ),
                  const SizedBox(width: AppDimensions.space8),
                  Flexible(
                    child: Text(
                      text,
                      style: context.text.labelMedium?.copyWith(
                        color: colors.onContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
