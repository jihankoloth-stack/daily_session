import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:mini_project/core/constants/auth_constants.dart';

/// Material 3 form field with unclipped notched floating label, 2px focus lift
/// + soft glow, icon scale/color animation, live valid check badge, password
/// rotation/scale eye toggle, and horizontal error shake.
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
      duration: const Duration(milliseconds: 450),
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
    final text = widget.controller.text;
    final validNow =
        text.isNotEmpty && (widget.liveValidator?.call(text) ?? false);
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
      if (hasError && !MediaQuery.disableAnimationsOf(context)) {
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
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final showFocusGlow = _focused && !_hasError && widget.enabled;
    final accentColor = _hasError
        ? AuthConstants.errorRed
        : (_focused ? AuthConstants.primaryBlue : AuthConstants.mutedText);

    return AnimatedBuilder(
      animation: _shakeController,
      builder: (context, child) {
        final t = _shakeController.value;
        final dx = disableAnimations
            ? 0.0
            : math.sin(t * math.pi * 4) * 8 * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: AnimatedContainer(
        duration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 240),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(
          0,
          (_focused && !disableAnimations) ? -2 : 0,
          0,
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Soft focus glow aligned to the 58px input box when there is no error text.
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 58,
              child: IgnorePointer(
                child: AnimatedContainer(
                  duration: disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 240),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: showFocusGlow
                        ? const [
                            BoxShadow(
                              color: Color(0x261D4ED8),
                              blurRadius: 16,
                              spreadRadius: 2,
                              offset: Offset(0, 6),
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
                floatingLabelBehavior: FloatingLabelBehavior.auto,
                labelStyle: const TextStyle(
                  color: AuthConstants.mutedText,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                ),
                floatingLabelStyle: TextStyle(
                  color: accentColor,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
                filled: true,
                fillColor: AuthConstants.cardWhite,
                isDense: false,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 18,
                ),
                prefixIcon: AnimatedScale(
                  scale: (_focused && !disableAnimations) ? 1.2 : 1.0,
                  duration: disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 240),
                  curve: Curves.easeOutBack,
                  child: TweenAnimationBuilder<Color?>(
                    tween: ColorTween(end: accentColor),
                    duration: disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 240),
                    builder: (context, color, _) =>
                        Icon(widget.prefixIcon, color: color, size: 22),
                  ),
                ),
                suffixIcon: _buildSuffix(disableAnimations),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(
                    color: AuthConstants.cardBorder,
                    width: 1.5,
                  ),
                ),
                disabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(
                    color: AuthConstants.cardBorder.withValues(alpha: 0.7),
                    width: 1.5,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(
                    color: AuthConstants.primaryBlue,
                    width: 1.8,
                  ),
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(
                    color: AuthConstants.errorRed,
                    width: 1.5,
                  ),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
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
      ),
    );
  }

  Widget? _buildSuffix(bool disableAnimations) {
    final hasCheck = widget.liveValidator != null && _isValid;
    if (widget.enablePasswordToggle) {
      return SizedBox(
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
                : const Duration(milliseconds: 240),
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
      );
    }

    if (widget.liveValidator == null) return null;

    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: AnimatedOpacity(
        opacity: hasCheck ? 1 : 0,
        duration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 200),
        child: AnimatedScale(
          scale: hasCheck ? 1 : 0,
          duration: disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 450),
          curve: Curves.elasticOut,
          child: Container(
            width: 22,
            height: 22,
            decoration: const BoxDecoration(
              color: AuthConstants.successGreen,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_rounded,
              color: Colors.white,
              size: 15,
            ),
          ),
        ),
      ),
    );
  }
}
