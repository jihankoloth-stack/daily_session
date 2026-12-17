import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:mini_project/core/constants/auth_constants.dart';

/// Material 3 form field with focus glow, icon animation, live valid check,
/// password visibility rotation/scale toggle, and horizontal error shake.
class AnimatedTextField extends StatefulWidget {
  const AnimatedTextField({
    super.key,
    required this.controller,
    required this.labelText,
    required this.hintText,
    required this.prefixIcon,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.enabled = true,
    this.obscureText = false,
    this.enablePasswordToggle = false,
    this.onToggleObscure,
    this.validator,
    this.liveValidator,
    this.onFieldSubmitted,
    this.onChanged,
  });

  final TextEditingController controller;
  final String labelText;
  final String hintText;
  final IconData prefixIcon;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final bool enabled;
  final bool obscureText;
  final bool enablePasswordToggle;
  final VoidCallback? onToggleObscure;
  final String? Function(String? value)? validator;
  final bool Function(String value)? liveValidator;
  final ValueChanged<String>? onFieldSubmitted;
  final ValueChanged<String>? onChanged;

  @override
  State<AnimatedTextField> createState() => _AnimatedTextFieldState();
}

class _AnimatedTextFieldState extends State<AnimatedTextField>
    with SingleTickerProviderStateMixin {
  final FocusNode _focusNode = FocusNode();
  late final AnimationController _shakeController;
  bool _focused = false;
  bool _hasError = false;
  bool _isValid = false;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _focusNode.addListener(_onFocusChanged);
    widget.controller.addListener(_onTextChanged);
    _syncValidState();
  }

  @override
  void didUpdateWidget(covariant AnimatedTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      widget.controller.addListener(_onTextChanged);
      _syncValidState();
    }
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    widget.controller.removeListener(_onTextChanged);
    _shakeController.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  void _onTextChanged() {
    _syncValidState();
  }

  void _syncValidState() {
    final validNow = widget.liveValidator?.call(widget.controller.text) ?? false;
    final clearError = _hasError && validNow;
    if (validNow != _isValid || clearError) {
      if (mounted) {
        setState(() {
          _isValid = validNow;
          if (clearError) _hasError = false;
        });
      }
    }
  }

  void _updateErrorState(bool hasError) {
    void apply() {
      if (!mounted) return;
      if (_hasError != hasError) {
        setState(() => _hasError = hasError);
      }
      if (hasError && !MediaQuery.of(context).disableAnimations) {
        _shakeController.forward(from: 0);
      }
    }

    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
      apply();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => apply());
    }
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    final showFocusGlow = _focused && !_hasError && widget.enabled;
    final iconColor = _hasError
        ? AuthConstants.errorRed
        : (_focused ? AuthConstants.primaryBlue : AuthConstants.mutedText);

    return AnimatedBuilder(
      animation: _shakeController,
      builder: (context, child) {
        final t = _shakeController.value;
        final dx = disableAnimations
            ? 0.0
            : math.sin(t * math.pi * 6) * 8 * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: Stack(
        children: [
          // Soft focus glow aligned to the input box height when there is no error text.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 54,
            child: IgnorePointer(
              child: AnimatedContainer(
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: showFocusGlow
                      ? [
                          BoxShadow(
                            color: AuthConstants.primaryBlue.withValues(
                              alpha: 0.14,
                            ),
                            blurRadius: 12,
                            spreadRadius: 1,
                          ),
                        ]
                      : const [],
                ),
              ),
            ),
          ),
          TextFormField(
            focusNode: _focusNode,
            controller: widget.controller,
            enabled: widget.enabled,
            obscureText: widget.obscureText,
            keyboardType: widget.keyboardType,
            textInputAction: widget.textInputAction,
            textCapitalization: widget.textCapitalization,
            onFieldSubmitted: widget.onFieldSubmitted,
            onChanged: widget.onChanged,
            validator: (value) {
              final result = widget.validator?.call(value);
              _updateErrorState(result != null);
              return result;
            },
            style: const TextStyle(
              color: AuthConstants.darkText,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              labelText: widget.labelText,
              hintText: widget.hintText,
              filled: true,
              fillColor: AuthConstants.fieldFill,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 16,
              ),
              prefixIcon: AnimatedScale(
                scale: (_focused && !disableAnimations) ? 1.12 : 1.0,
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                child: Icon(widget.prefixIcon, color: iconColor),
              ),
              suffixIcon: _buildSuffix(disableAnimations),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AuthConstants.fieldBorder),
              ),
              disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: AuthConstants.fieldBorder.withValues(alpha: 0.7),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: AuthConstants.primaryBlue,
                  width: 1.8,
                ),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: AuthConstants.errorRed,
                  width: 1.4,
                ),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: AuthConstants.errorRed,
                  width: 1.8,
                ),
              ),
              errorStyle: const TextStyle(
                color: AuthConstants.errorRed,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget? _buildSuffix(bool disableAnimations) {
    final hasCheck = widget.liveValidator != null && _isValid;
    if (!hasCheck && !widget.enablePasswordToggle) return null;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.liveValidator != null)
          AnimatedOpacity(
            opacity: hasCheck ? 1 : 0,
            duration: disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 200),
            child: AnimatedScale(
              scale: hasCheck ? 1 : 0.2,
              duration: disableAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 320),
              curve: Curves.elasticOut,
              child: const Padding(
                padding: EdgeInsets.only(right: 6),
                child: Icon(
                  Icons.check_circle_rounded,
                  color: AuthConstants.successGreen,
                  size: 20,
                ),
              ),
            ),
          ),
        if (widget.enablePasswordToggle)
          SizedBox(
            width: AuthConstants.minTouchTarget,
            height: AuthConstants.minTouchTarget,
            child: IconButton(
              onPressed: widget.enabled
                  ? () {
                      HapticFeedback.selectionClick();
                      widget.onToggleObscure?.call();
                    }
                  : null,
              tooltip: widget.obscureText ? 'Show password' : 'Hide password',
              icon: AnimatedSwitcher(
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                transitionBuilder: (child, anim) => RotationTransition(
                  turns: Tween<double>(begin: 0.75, end: 1.0).animate(anim),
                  child: ScaleTransition(scale: anim, child: child),
                ),
                child: Icon(
                  widget.obscureText
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  key: ValueKey<bool>(widget.obscureText),
                  color: AuthConstants.mutedText,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
