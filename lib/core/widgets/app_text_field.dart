import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_colors.dart';

TextStyle fieldLabelStyle([BuildContext? context]) => GoogleFonts.dmSans(
      fontSize: 12.5,
      fontWeight: FontWeight.w700,
      color: context != null ? AppColors.of(context).text : AppColors.text,
    );

/// Error line under a field: red icon + bold red text (as on screen 05).
class FieldError extends StatelessWidget {
  const FieldError(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(Icons.error_outline, size: 15, color: c.error),
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.dmSans(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: c.error,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Labeled text field that works inside a [Form] and shows its error
/// message under the field. Validation always reads [controller].
class AppTextField extends FormField<String> {
  AppTextField({
    super.key,
    required TextEditingController controller,
    required String label,
    String? hint,
    String? Function(String?)? validate,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    ValueChanged<String>? onSubmitted,
    Iterable<String>? autofillHints,
    int maxLines = 1,
    bool obscure = false,
    bool showPasswordToggle = false,
    bool readOnly = false,
    VoidCallback? onTap,
    Widget? prefixIcon,
    Widget? suffixIcon,
    ValueChanged<String>? onChanged,
    List<TextInputFormatter>? inputFormatters,
    Color? fillColor,
    String? helper,
    TextCapitalization textCapitalization = TextCapitalization.none,
  }) : super(
          initialValue: controller.text,
          validator: (_) => validate?.call(controller.text),
          builder: (state) => _AppTextFieldBody(
            state: state,
            controller: controller,
            label: label,
            hint: hint,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            onSubmitted: onSubmitted,
            autofillHints: autofillHints,
            maxLines: maxLines,
            obscure: obscure,
            showPasswordToggle: showPasswordToggle,
            readOnly: readOnly,
            onTap: onTap,
            prefixIcon: prefixIcon,
            suffixIcon: suffixIcon,
            onChanged: onChanged,
            inputFormatters: inputFormatters,
            fillColor: fillColor,
            helper: helper,
            textCapitalization: textCapitalization,
          ),
        );
}

class _AppTextFieldBody extends StatefulWidget {
  const _AppTextFieldBody({
    required this.state,
    required this.controller,
    required this.label,
    this.hint,
    this.keyboardType,
    this.textInputAction,
    this.onSubmitted,
    this.autofillHints,
    required this.maxLines,
    required this.obscure,
    required this.showPasswordToggle,
    required this.readOnly,
    this.onTap,
    this.prefixIcon,
    this.suffixIcon,
    this.onChanged,
    this.inputFormatters,
    this.fillColor,
    this.helper,
    required this.textCapitalization,
  });

  final FormFieldState<String> state;
  final TextEditingController controller;
  final String label;
  final String? hint;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final Iterable<String>? autofillHints;
  final int maxLines;
  final bool obscure;
  final bool showPasswordToggle;
  final bool readOnly;
  final VoidCallback? onTap;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final ValueChanged<String>? onChanged;
  final List<TextInputFormatter>? inputFormatters;
  final Color? fillColor;
  final String? helper;
  final TextCapitalization textCapitalization;

  @override
  State<_AppTextFieldBody> createState() => _AppTextFieldBodyState();
}

class _AppTextFieldBodyState extends State<_AppTextFieldBody> {
  late bool _obscured = widget.obscure;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final hasError = widget.state.hasError;
    OutlineInputBorder border(Color color, double w) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: w),
        );

    Widget? resolvedSuffix = widget.suffixIcon;
    if (widget.showPasswordToggle) {
      resolvedSuffix = IconButton(
        tooltip: _obscured ? 'Show password' : 'Hide password',
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        icon: Icon(
          _obscured ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          size: 19,
          color: c.muted,
        ),
        onPressed: () => setState(() => _obscured = !_obscured),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label.isNotEmpty) ...[
          Text(widget.label, style: fieldLabelStyle(context)),
          const SizedBox(height: 5),
        ],
        TextField(
          controller: widget.controller,
          keyboardType: widget.keyboardType,
          textInputAction: widget.textInputAction,
          onSubmitted: widget.onSubmitted,
          autofillHints: widget.autofillHints,
          maxLines: widget.obscure ? 1 : widget.maxLines,
          obscureText: _obscured,
          readOnly: widget.readOnly,
          onTap: widget.onTap,
          inputFormatters: widget.inputFormatters,
          textCapitalization: widget.textCapitalization,
          style: GoogleFonts.dmSans(fontSize: 14, color: c.text),
          onChanged: (v) {
            widget.state.didChange(v);
            widget.onChanged?.call(v);
          },
          decoration: InputDecoration(
            hintText: widget.hint,
            prefixIcon: widget.prefixIcon,
            suffixIcon: resolvedSuffix,
            fillColor: widget.fillColor ?? c.surface,
            enabledBorder: hasError
                ? border(c.error, 1.8)
                : border(c.inputBorder, 1),
            focusedBorder: hasError
                ? border(c.error, 1.8)
                : border(c.primary, 1.8),
          ),
        ),
        if (hasError) FieldError(widget.state.errorText!),
        if (!hasError && widget.helper != null)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              widget.helper!,
              style: GoogleFonts.dmSans(fontSize: 12, color: c.muted),
            ),
          ),
      ],
    );
  }
}

/// Labeled dropdown with the same look as [AppTextField].
class AppDropdown<T> extends StatelessWidget {
  const AppDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.itemLabel,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<T> items;
  final String Function(T) itemLabel;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: fieldLabelStyle(context)),
        const SizedBox(height: 6),
        DropdownButtonFormField<T>(
          initialValue: value,
          isExpanded: true,
          dropdownColor: c.surface,
          icon: Icon(Icons.keyboard_arrow_down, color: c.muted),
          style: GoogleFonts.dmSans(fontSize: 14, color: c.text),
          decoration: const InputDecoration(),
          items: [
            for (final item in items)
              DropdownMenuItem(value: item, child: Text(itemLabel(item))),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ],
    );
  }
}
