import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/zev_theme.dart';
import '../utils/text_direction_helper.dart';

/// Next-Generation Modern Input Field for ZEV.
/// Reacts to focus with Electric Cyan (#00D4FF) highlight and subtle ambient glow.
class ZevTextField extends StatefulWidget {
  final String label;
  final String hint;
  final TextEditingController controller;
  final IconData prefixIcon;
  final bool isPassword;
  final bool isObscured;
  final Widget? suffixIcon;
  final TextInputType keyboardType;
  final TextInputAction textInputAction;
  final int maxLines;
  final int? maxLength;
  final List<TextInputFormatter>? inputFormatters;
  final bool isReadOnly;
  final VoidCallback? onTap;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final Color? borderColor;
  final Color? focusedBorderColor;

  const ZevTextField({
    super.key,
    required this.label,
    required this.hint,
    required this.controller,
    required this.prefixIcon,
    this.isPassword = false,
    this.isObscured = false,
    this.suffixIcon,
    this.keyboardType = TextInputType.text,
    this.textInputAction = TextInputAction.next,
    this.maxLines = 1,
    this.maxLength,
    this.inputFormatters,
    this.isReadOnly = false,
    this.onTap,
    this.autofillHints,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.borderColor,
    this.focusedBorderColor,
  });

  @override
  State<ZevTextField> createState() => _ZevTextFieldState();
}

class _ZevTextFieldState extends State<ZevTextField> {
  late FocusNode _internalFocusNode;
  bool _isFocused = false;

  FocusNode get _effectiveFocusNode => widget.focusNode ?? _internalFocusNode;

  @override
  void initState() {
    super.initState();
    _internalFocusNode = FocusNode();
    _effectiveFocusNode.addListener(_handleFocusChange);
    widget.controller.addListener(_handleTextChange);
  }

  void _handleTextChange() {
    if (mounted) setState(() {});
  }

  void _handleFocusChange() {
    if (mounted) {
      setState(() => _isFocused = _effectiveFocusNode.hasFocus);
    }
  }

  @override
  void didUpdateWidget(ZevTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller.removeListener(_handleTextChange);
      widget.controller.addListener(_handleTextChange);
    }
    if (widget.focusNode != oldWidget.focusNode) {
      oldWidget.focusNode?.removeListener(_handleFocusChange);
      _effectiveFocusNode.addListener(_handleFocusChange);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleTextChange);
    _effectiveFocusNode.removeListener(_handleFocusChange);
    _internalFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label.isNotEmpty || widget.maxLength != null) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (widget.label.isNotEmpty)
                Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _isFocused
                        ? ZevColors.primaryBlue
                        : (isDark
                            ? const Color(0xFF94A3B8)
                            : ZevColors.textSecondary),
                    letterSpacing: 0.3,
                  ),
                ),
              if (widget.maxLength != null)
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: widget.controller,
                  builder: (context, value, _) {
                    final len = value.text.characters.length;
                    final isAtLimit = len >= widget.maxLength!;
                    final isNearLimit = len >= widget.maxLength! * 0.9;
                    return Text(
                      '$len / ${widget.maxLength}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isAtLimit
                            ? const Color(0xFFEF4444)
                            : (isNearLimit
                                ? const Color(0xFFF59E0B)
                                : (isDark
                                    ? const Color(0xFF64748B)
                                    : const Color(0xFF94A3B8))),
                      ),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: _isFocused
                ? (isDark ? const Color(0xFF1E293B) : Colors.white)
                : (isDark ? const Color(0xFF1A2234) : ZevColors.softSurface),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: widget.borderColor ??
                  (_isFocused
                      ? (widget.focusedBorderColor ?? ZevColors.primaryBlue)
                      : (isDark ? const Color(0xFF1E293B) : ZevColors.border)),
              width: (_isFocused || widget.borderColor != null) ? 1.8 : 1.2,
            ),
            boxShadow: (_isFocused || widget.borderColor != null)
                ? [
                    BoxShadow(
                      color: (widget.borderColor ?? ZevColors.primaryBlue)
                          .withValues(alpha: isDark ? 0.30 : 0.20),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: TextField(
            controller: widget.controller,
            focusNode: _effectiveFocusNode,
            textDirection: TextDirectionHelper.getDirection(widget.controller.text),
            readOnly: widget.isReadOnly,
            onTap: widget.onTap,
            obscureText: widget.isObscured,
            keyboardType: widget.keyboardType,
            textInputAction: widget.textInputAction,
            autofillHints: widget.autofillHints,
            maxLines: widget.maxLines,
            inputFormatters: [
              if (widget.maxLength != null)
                LengthLimitingTextInputFormatter(widget.maxLength),
              ...?widget.inputFormatters,
            ],
            cursorColor: ZevColors.primaryBlue,
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
            style: TextStyle(
              color: isDark ? const Color(0xFFF8FAFC) : ZevColors.deepNavy,
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(
                horizontal: 14,
                vertical: widget.maxLines > 1 ? 14 : 14,
              ),
              hintText: widget.hint,
              hintStyle: TextStyle(
                color: isDark ? const Color(0xFF64748B) : ZevColors.textMuted,
                fontSize: 13.5,
                fontWeight: FontWeight.w400,
              ),
              prefixIcon: Icon(
                widget.prefixIcon,
                size: 20,
                color: _isFocused
                    ? ZevColors.primaryBlue
                    : (isDark ? const Color(0xFF94A3B8) : ZevColors.textMuted),
              ),
              suffixIcon: widget.suffixIcon,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
        ),
      ],
    );
  }
}

