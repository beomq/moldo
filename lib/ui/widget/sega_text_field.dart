import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';

/// Sega Design System text field.
///
/// - 0px radius, 2px borderDefault
/// - focus 시 4px solid brand offset shadow
class SegaTextField extends StatelessWidget {
  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final String? helper;
  final String? errorText;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  final bool readOnly;
  final int? maxLines;
  final int? minLines;
  final Widget? prefix;
  final Widget? suffix;
  final bool enabled;
  final FocusNode? focusNode;
  final String? Function(String?)? validator;

  const SegaTextField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.helper,
    this.errorText,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.onTap,
    this.readOnly = false,
    this.maxLines = 1,
    this.minLines,
    this.prefix,
    this.suffix,
    this.enabled = true,
    this.focusNode,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    final theme = Theme.of(context);

    final inputDecoration = InputDecoration(
      labelText: label,
      hintText: hint,
      helperText: helper,
      errorText: errorText,
      prefixIcon: prefix != null
          ? Padding(
              padding: const EdgeInsets.only(left: 14, right: 8),
              child: prefix,
            )
          : null,
      suffixIcon: suffix != null
          ? Padding(
              padding: const EdgeInsets.only(left: 8, right: 14),
              child: suffix,
            )
          : null,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    );

    return Theme(
      data: theme.copyWith(
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: enabled ? c.neutralPrimarySoft : c.disabled,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: errorText != null
                  ? c.borderDanger
                  : c.borderDefault.withValues(alpha: 0.5),
              width: SegaSpacing.borderEmphasis,
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: errorText != null
                  ? c.borderDanger
                  : c.borderDefault.withValues(alpha: 0.5),
              width: SegaSpacing.borderEmphasis,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: c.borderBrand,
              width: SegaSpacing.borderEmphasis,
            ),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: c.borderDanger,
              width: SegaSpacing.borderEmphasis,
            ),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: c.borderDanger,
              width: SegaSpacing.borderEmphasis,
            ),
          ),
          disabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: c.borderLight,
              width: SegaSpacing.borderEmphasis,
            ),
          ),
          hintStyle: SegaTextStyles.body.copyWith(color: c.bodySubtle),
          labelStyle: SegaTextStyles.inputLabel.copyWith(color: c.heading),
          helperStyle: SegaTextStyles.bodySmall.copyWith(color: c.bodySubtle),
          errorStyle: SegaTextStyles.bodySmall.copyWith(color: c.fgDanger),
        ),
      ),
      child: TextFormField(
        controller: controller,
        focusNode: focusNode,
        enabled: enabled,
        obscureText: obscureText,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        onChanged: onChanged,
        onTap: onTap,
        readOnly: readOnly,
        maxLines: maxLines,
        minLines: minLines,
        validator: validator,
        style: SegaTextStyles.body
            .copyWith(color: enabled ? c.heading : c.fgDisabled),
        decoration: inputDecoration,
      ),
    );
  }
}
