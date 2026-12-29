import 'package:UangKu/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/pressable.dart';

class FormFieldHeader extends StatelessWidget {
  const FormFieldHeader({
    super.key,
    required this.label,
    this.isRequired = false,
    this.onClose,
    this.onTap,
  });

  final String label;
  final bool isRequired;
  final VoidCallback? onClose;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final title = Text.rich(
      TextSpan(
        text: label,
        children: [
          if (isRequired)
            TextSpan(
              text: ' *',
              style: TextStyle(color: context.extra.error.foreground),
            ),
        ],
      ),
      style: context.text.labelSmall,
      semanticsLabel: isRequired ? context.tr('{0}, required', [label]) : label,
    );
    final header = Column(
      children: [
        Row(
          children: [
            Expanded(
              child: FormFieldPair.inRow(context)
                  ? SizedBox(
                      height: MediaQuery.textScalerOf(context).scale(18),
                      child: FittedBox(
                        alignment: AlignmentDirectional.centerStart,
                        fit: BoxFit.scaleDown,
                        child: title,
                      ),
                    )
                  : title,
            ),
            if (onClose != null)
              IconButton(
                tooltip: context.tr('Remove {0}', [label.toLowerCase()]),
                onPressed: onClose,
                icon: const Icon(
                  PhosphorIconsBold.x,
                  size: AppDimensions.iconSize,
                ),
              ),
          ],
        ),
        const SizedBox(height: AppDimensions.space4),
      ],
    );
    if (onTap == null) return header;
    return ExcludeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: header,
      ),
    );
  }
}

/// Keep the two headings on one line while the inputs are side by side.
class _PairedFields extends InheritedWidget {
  const _PairedFields({required super.child});

  @override
  bool updateShouldNotify(_PairedFields oldWidget) => false;
}

class FormFieldPair extends StatelessWidget {
  static bool inRow(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PairedFields>() != null;

  const FormFieldPair({
    super.key,
    required this.leading,
    required this.trailing,
    this.compactTrailing = false,
  }) : _actions = false;

  const FormFieldPair.actions({
    super.key,
    required this.leading,
    required this.trailing,
  }) : compactTrailing = false,
       _actions = true;

  final Widget leading;
  final Widget trailing;
  final bool compactTrailing;
  final bool _actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scaler = MediaQuery.textScalerOf(context);
      final minRowWidth = compactTrailing
          ? scaler.scale(280)
          : _actions
          ? 256
          : 310;
      if (constraints.maxWidth < minRowWidth || scaler.scale(14) > 18) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: _actions ? AppDimensions.space8 : AppDimensions.space16,
          children: [leading, trailing],
        );
      }
      final row = Row(
        crossAxisAlignment: _actions
            ? CrossAxisAlignment.stretch
            : CrossAxisAlignment.start,
        spacing: AppDimensions.space8,
        children: [
          Expanded(child: leading),
          if (compactTrailing)
            SizedBox(
              width: ((constraints.maxWidth - AppDimensions.space8) / 3).clamp(
                // Leave room for a three-letter code, caret and field padding.
                scaler.scale(104),
                constraints.maxWidth,
              ),
              child: trailing,
            )
          else
            Expanded(child: trailing),
        ],
      );
      // Keep both buttons the same height when one label wraps.
      return _actions ? IntrinsicHeight(child: row) : _PairedFields(child: row);
    },
  );
}

class FormPickerField extends StatelessWidget {
  const FormPickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onPressed,
    this.leading,
    this.trailing,
    this.footer,
    this.onClose,
    this.isRequired = false,
  });

  final String label;
  final String value;
  final VoidCallback onPressed;
  final Widget? leading;
  final Widget? trailing;
  final Widget? footer;
  final VoidCallback? onClose;
  final bool isRequired;

  @override
  Widget build(BuildContext context) {
    final picker = FormPickerButton(
      value: value,
      semanticsLabel: isRequired
          ? '${context.tr('{0}, required', [label])}, $value'
          : '$label, $value',
      leading: leading,
      trailing: trailing ?? FormPickerButton.caret,
      onPressed: onPressed,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormFieldHeader(
          label: label,
          isRequired: isRequired,
          onTap: onClose == null ? onPressed : null,
          onClose: onClose,
        ),
        FormFieldSurface(
          child: footer == null
              ? picker
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [picker, const Divider(height: 1), footer!],
                ),
        ),
      ],
    );
  }
}

/// The closed picker control, also used by fields that share one heading.
class FormPickerButton extends StatelessWidget {
  const FormPickerButton({
    super.key,
    required this.value,
    required this.semanticsLabel,
    required this.onPressed,
    this.leading,
    this.trailing = caret,
    this.singleLine = false,
  });

  static const caret = Icon(
    PhosphorIconsBold.caretDown,
    size: AppDimensions.iconSize,
  );

  final String value;
  final String semanticsLabel;
  final VoidCallback onPressed;
  final Widget? leading;
  final Widget? trailing;
  final bool singleLine;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      value,
      style: context.text.labelMedium,
      semanticsLabel: semanticsLabel,
    );
    return TextButton(
      style: FormFieldSurface.pickerStyle(context).copyWith(
        minimumSize: const WidgetStatePropertyAll(
          Size(0, AppDimensions.controlHeight),
        ),
        overlayColor: Pressable.focusOverlay(context.theme.focusColor),
      ),
      onPressed: onPressed,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: AppDimensions.space8,
        children: [
          ?leading,
          Flexible(
            fit: trailing == null ? FlexFit.loose : FlexFit.tight,
            child: singleLine
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: label,
                  )
                : label,
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class FormFieldSurface extends StatelessWidget {
  const FormFieldSurface({
    super.key,
    this.search = false,
    this.border,
    this.borderRadius = AppDimensions.controlRadius,
    required this.child,
  });

  final BoxBorder? border;
  final bool search;
  final BorderRadius borderRadius;
  final Widget child;

  static const restingBorder = OutlineInputBorder(
    borderRadius: AppDimensions.controlRadius,
    borderSide: BorderSide.none,
  );

  static const inputDecoration = InputDecoration(
    filled: false,
    enabledBorder: restingBorder,
    disabledBorder: restingBorder,
  );

  static InputDecoration searchDecoration(BuildContext context, String hint) =>
      inputDecoration.copyWith(
        hintText: hint,
        prefixIcon: Icon(
          PhosphorIconsBold.magnifyingGlass,
          size: AppDimensions.iconSize,
          color: context.colors.onSurfaceVariant,
        ),
      );

  static ButtonStyle pickerStyle(BuildContext context) =>
      TextButton.styleFrom(
        foregroundColor: context.colors.onSurface,
        shape: const RoundedRectangleBorder(
          borderRadius: AppDimensions.controlRadius,
        ),
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.space16),
        minimumSize: const Size(0, AppDimensions.touchTarget),
      ).copyWith(
        side: WidgetStateBorderSide.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? BorderSide(color: context.extra.primaryAction, width: 2)
              : BorderSide.none,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final glass = context.glass;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: glass != null
            ? null
            : search
            ? colors.surfaceContainerLow
            : colors.surface,
        gradient: glass?.panel,
        borderRadius: borderRadius,
        border:
            border ??
            (glass != null
                ? null
                : search
                ? Border.all(color: colors.outlineVariant)
                : Border.fromBorderSide(AppSurface.edge(colors))),
        boxShadow: search ? null : glass?.shadows ?? AppSurface.shadows(colors),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: glass == null || border != null
            ? child
            : GlassFinish(
                shape: RoundedRectangleBorder(borderRadius: borderRadius),
                rim: glass.rim,
                child: child,
              ),
      ),
    );
  }
}
