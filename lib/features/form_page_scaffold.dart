import 'package:UangKu/l10n/app_language.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/number_pad.dart';
import 'package:UangKu/widgets/reveal.dart';

class FormPageScaffold<T> extends StatefulWidget {
  final String title;
  final String saveLabel;
  final Widget? header;
  final Widget? trailing;

  /// Rebuilds the shell (button state) when this changes.
  final Listenable listenable;
  final bool Function() isValid;

  /// Return false to keep the form and its draft open.
  final Future<bool> Function()? confirmSave;

  /// Return a value to pop with, or null. Throw to show an error.
  final Future<T?> Function() onSave;

  /// Wrap a database save that can require wallet confirmation or be declined.
  final Future<bool> Function(Future<void> Function() save)? guardSave;

  final Widget body;

  final Widget? optionalActions;
  final NumberPad? Function(BuildContext context)? keyboardBuilder;

  const FormPageScaffold({
    super.key,
    required this.title,
    required this.saveLabel,
    required this.listenable,
    required this.isValid,
    required this.onSave,
    this.guardSave,
    this.confirmSave,
    required this.body,
    this.header,
    this.optionalActions,
    this.keyboardBuilder,
    this.trailing,
  });

  @override
  State<FormPageScaffold<T>> createState() => _FormPageScaffoldState<T>();
}

enum _SaveState { idle, confirming, saving }

class _FormPageScaffoldState<T> extends State<FormPageScaffold<T>> {
  final _scroll = ScrollController();
  _SaveState _saveState = _SaveState.idle;
  bool get _busy => _saveState != _SaveState.idle;
  bool get _sharedDock => widget.keyboardBuilder != null;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    try {
      final confirm = widget.confirmSave;
      if (confirm != null) {
        setState(() => _saveState = _SaveState.confirming);
        final proceed = await confirm();
        if (!mounted) return;
        if (!proceed) {
          setState(() => _saveState = _SaveState.idle);
          return;
        }
      }
      final guard = widget.guardSave;
      setState(
        () => _saveState = guard == null
            ? _SaveState.saving
            : _SaveState.confirming,
      );
      T? result;
      if (guard == null) {
        result = await widget.onSave();
      } else {
        final saved = await guard(() async {
          result = await widget.onSave();
        });
        if (!mounted) return;
        if (!saved) {
          setState(() => _saveState = _SaveState.idle);
          return;
        }
      }
      if (!mounted) return;
      setState(() => _saveState = _SaveState.idle);
      Navigator.pop(context, result);
    } catch (e, st) {
      debugPrint('Save failed: $e\n$st');
      if (!mounted) return;
      setState(() => _saveState = _SaveState.idle);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr('Could not save: {0}', [localizedError(e)])),
        ),
      );
    }
  }

  Widget _buildForm(bool canSave, NumberPad? keyboard) {
    const horizontalPadding = AppDimensions.formHorizontalPadding;
    final keyboardInset = NumberPadDock.keyboardInsetOf(context);
    final saveButton = FilledButton(
      onPressed: canSave ? _save : null,
      child: _saveState == _SaveState.saving
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(widget.saveLabel),
    );

    final actions = widget.optionalActions;
    final footer = Column(
      mainAxisSize: MainAxisSize.min,
      spacing: AppDimensions.space8,
      children: [
        ?actions,
        SizedBox(width: double.infinity, child: saveButton),
      ].staggered(dy: 0),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        // Keep the full page height as either keyboard shrinks the viewport.
        final pageHeight =
            constraints.maxHeight + (_sharedDock ? 0 : keyboardInset);
        final dockedKeyboard = keyboard == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(
                  left: AppDimensions.space8,
                  right: AppDimensions.space8,
                  top: AppDimensions.space8,
                ),
                child: GestureDetector(
                  onVerticalDragUpdate: (details) {
                    if (details.delta.dy > 0 && keyboard.controller.isOpen) {
                      keyboard.controller.done();
                    }
                  },
                  child: keyboard,
                ),
              );
        final fields = NotificationListener<ScrollStartNotification>(
          onNotification: (notification) {
            // Only a user drag should dismiss the pad. Revealing an input
            // also scrolls the form as the pad slides into place.
            if (notification.depth == 0 &&
                notification.metrics.axis == Axis.vertical &&
                notification.dragDetails != null) {
              keyboard?.controller.done();
            }
            return false;
          },
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (notification) {
              if (notification.depth == 0 &&
                  notification.metrics.axis == Axis.vertical) {
                keyboard?.controller.ensureFieldVisible();
              }
              return false;
            },
            child: SingleChildScrollView(
              controller: _scroll,
              padding: horizontalPadding,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: pageHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppDimensions.space32,
                  children: [widget.body, footer],
                ),
              ),
            ),
          ),
        );
        if (!_sharedDock) return fields;
        final dock = NumberPadDock(
          keyboardInset: keyboardInset,
          child: dockedKeyboard,
        );
        return CustomMultiChildLayout(
          delegate: _FormLayout(keyboardInset),
          children: [
            LayoutId(id: _FormLayer.fields, child: fields),
            LayoutId(id: _FormLayer.pad, child: dock),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    const horizontalPadding = AppDimensions.formHorizontalPadding;
    return Scaffold(
      resizeToAvoidBottomInset: !_sharedDock,
      body: AbsorbPointer(
        absorbing: _busy,
        child: SafeArea(
          maintainBottomViewPadding: _sharedDock,
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppDimensions.space8),
            child: AnimatedBuilder(
              animation: widget.listenable,
              builder: (context, _) {
                return Column(
                  children: [
                    Padding(
                      padding: horizontalPadding,
                      child: _TopBar(
                        title: widget.title,
                        trailing: widget.trailing,
                      ),
                    ),
                    const SizedBox(height: AppDimensions.space8),
                    if (widget.header != null) ...[
                      Padding(
                        padding: horizontalPadding,
                        child: Reveal(dy: 0, child: widget.header!),
                      ),
                      const SizedBox(height: AppDimensions.space16),
                    ],
                    Expanded(
                      child: _buildForm(
                        widget.isValid() && !_busy,
                        widget.keyboardBuilder?.call(context),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

enum _FormLayer { fields, pad }

/// Anchor the pad to the page. Only the visible scroll viewport changes,
/// so the fields and Save keep their normal full-page layout.
class _FormLayout extends MultiChildLayoutDelegate {
  _FormLayout(this.keyboardInset);

  final double keyboardInset;

  @override
  void performLayout(Size size) {
    final pad = layoutChild(_FormLayer.pad, BoxConstraints.loose(size));
    positionChild(_FormLayer.pad, Offset(0, size.height - pad.height));

    // During a handoff the system keyboard and pad cover the same area.
    final covered = math.max(keyboardInset, pad.height);
    layoutChild(
      _FormLayer.fields,
      BoxConstraints.tightFor(
        width: size.width,
        height: math.max(0.0, size.height - covered),
      ),
    );
  }

  @override
  bool shouldRelayout(_FormLayout oldDelegate) =>
      keyboardInset != oldDelegate.keyboardInset;
}

class _TopBar extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const _TopBar({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppDimensions.controlHeight),
      child: Row(
        children: [
          const CloseButton(),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: context.text.titleMedium,
            ),
          ),
          SizedBox(
            width: 48,
            child: trailing == null
                ? null
                : Align(alignment: Alignment.centerRight, child: trailing),
          ),
        ],
      ),
    );
  }
}
