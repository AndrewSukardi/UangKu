import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;

import 'package:UangKu/core/app_motion.dart';
import 'package:UangKu/theme/theme_extensions.dart';

typedef SwipeRowAction = ({
  String label,
  IconData icon,
  Color foreground,
  VoidCallback run,
});

class SwipeActionRow extends StatefulWidget {
  const SwipeActionRow({
    super.key,
    required this.actions,
    this.onTap,
    required this.child,
  });

  final List<SwipeRowAction> actions;
  final VoidCallback? onTap;
  final Widget child;

  @override
  State<SwipeActionRow> createState() => _SwipeActionRowState();
}

class _SwipeActionRowState extends State<SwipeActionRow> {
  double _offset = 0;
  bool _dragging = false;

  double get _revealWidth =>
      widget.actions.length * AppDimensions.touchTarget +
      (widget.actions.length + 3) * AppDimensions.space8;

  void _move(double offset, {bool dragging = false}) => setState(() {
    _offset = offset;
    _dragging = dragging;
  });

  void _run(SwipeRowAction action) {
    if (_offset != 0) _move(0);
    action.run();
  }

  @override
  Widget build(BuildContext context) => TapRegion(
    onTapOutside: (_) {
      if (_offset != 0) _move(0);
    },
    child: LayoutBuilder(
      builder: (context, constraints) => ClipRect(
        child: Stack(
          children: [
            if (_offset != 0)
              Positioned.fill(
                child: Align(
                  alignment: _offset > 0
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  child: Padding(
                    padding: AppDimensions.formHorizontalPadding,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: AppDimensions.space8,
                      children: [
                        for (final action in widget.actions)
                          IconButton(
                            style: IconButton.styleFrom(
                              foregroundColor: action.foreground,
                              minimumSize: const Size.square(
                                AppDimensions.touchTarget,
                              ),
                              iconSize: AppDimensions.iconSize,
                            ),
                            tooltip: action.label,
                            onPressed: () => _run(action),
                            icon: Icon(action.icon),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            AnimatedSlide(
              offset: Offset(_offset / constraints.maxWidth, 0),
              duration: _dragging
                  ? Duration.zero
                  : AppMotion.transitionFor(context),
              curve: Curves.easeOutCubic,
              child: Semantics(
                button: widget.onTap != null,
                customSemanticsActions: {
                  for (final action in widget.actions)
                    CustomSemanticsAction(label: action.label): () =>
                        _run(action),
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  dragStartBehavior: DragStartBehavior.down,
                  onTap: _offset == 0 ? widget.onTap : () => _move(0),
                  onLongPress: () => _move(_offset == 0 ? -_revealWidth : 0),
                  onHorizontalDragStart: (_) => _move(_offset, dragging: true),
                  onHorizontalDragUpdate: (details) => _move(
                    (_offset + details.primaryDelta!).clamp(
                      -_revealWidth,
                      _revealWidth,
                    ),
                    dragging: true,
                  ),
                  onHorizontalDragEnd: (_) => _move(
                    _offset.abs() >= _revealWidth / 3
                        ? _revealWidth * _offset.sign
                        : 0,
                  ),
                  onHorizontalDragCancel: () => _move(0),
                  child: widget.child,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
