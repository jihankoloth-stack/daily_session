import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mini_project/core/constants/auth_constants.dart';
import 'package:mini_project/models/user_model.dart';

/// Searchable advisor selector field with responsive mobile sheet / desktop dialog.
class AdvisorPickerField extends StatelessWidget {
  const AdvisorPickerField({
    super.key,
    required this.advisors,
    required this.selectedAdvisor,
    required this.loadingAdvisors,
    required this.enabled,
    required this.onChanged,
    this.advisorLoadError,
    this.onRetry,
  });

  final List<AdvisorOption> advisors;
  final AdvisorOption? selectedAdvisor;
  final bool loadingAdvisors;
  final bool enabled;
  final ValueChanged<AdvisorOption> onChanged;
  final String? advisorLoadError;
  final VoidCallback? onRetry;

  Future<void> _openPicker(
    BuildContext context,
    FormFieldState<AdvisorOption> field,
  ) async {
    if (!enabled || loadingAdvisors || advisors.isEmpty) return;
    HapticFeedback.lightImpact();

    final isMobile =
        MediaQuery.sizeOf(context).width < AuthConstants.tabletBreakpoint;
    final disableAnimations = MediaQuery.of(context).disableAnimations;

    final AdvisorOption? picked;
    if (isMobile) {
      picked = await showModalBottomSheet<AdvisorOption>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AuthConstants.cardWhite,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (sheetContext) => FractionallySizedBox(
          heightFactor: 0.72,
          child: SafeArea(
            top: false,
            child: _AdvisorPickerBody(
              advisors: advisors,
              selectedId: selectedAdvisor?.id,
              isBottomSheet: true,
            ),
          ),
        ),
      );
    } else {
      picked = await showGeneralDialog<AdvisorOption>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Select Your Advisor',
        barrierColor: Colors.black54,
        transitionDuration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 260),
        pageBuilder: (dialogContext, animation, secondaryAnimation) {
          return Center(
            child: Material(
              color: Colors.transparent,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 440,
                  maxHeight: 500,
                ),
                child: Container(
                  margin: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AuthConstants.cardWhite,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AuthConstants.cardBorder),
                    boxShadow: [
                      BoxShadow(
                        color: AuthConstants.brandNavy.withValues(alpha: 0.16),
                        blurRadius: 32,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: _AdvisorPickerBody(
                    advisors: advisors,
                    selectedId: selectedAdvisor?.id,
                    isBottomSheet: false,
                  ),
                ),
              ),
            ),
          );
        },
        transitionBuilder: (dialogContext, animation, secondaryAnimation, child) {
          if (disableAnimations) return child;
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved),
              child: child,
            ),
          );
        },
      );
    }

    if (picked != null && context.mounted) {
      field.didChange(picked);
      onChanged(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    final displayText = loadingAdvisors
        ? 'Loading active advisors...'
        : (selectedAdvisor?.name ??
              (advisors.isEmpty
                  ? 'No active advisors available'
                  : 'Tap to search & select advisor'));

    return FormField<AdvisorOption>(
      initialValue: selectedAdvisor,
      validator: (value) {
        if ((selectedAdvisor ?? value) == null) {
          return 'Please select your advisor';
        }
        return null;
      },
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: (!enabled || loadingAdvisors)
                ? null
                : () => _openPicker(context, field),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: 'Select Your Advisor',
                hintText: 'Choose an active advisor',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                labelStyle: const TextStyle(
                  color: AuthConstants.mutedText,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                ),
                floatingLabelStyle: TextStyle(
                  color: selectedAdvisor != null
                      ? AuthConstants.primaryBlue
                      : AuthConstants.mutedText,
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
                prefixIcon: Icon(
                  Icons.supervisor_account_outlined,
                  color: selectedAdvisor != null
                      ? AuthConstants.primaryBlue
                      : AuthConstants.mutedText,
                ),
                suffixIcon: loadingAdvisors
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: AuthConstants.mutedText,
                      ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(
                    color: AuthConstants.cardBorder,
                    width: 1.5,
                  ),
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(
                    color: AuthConstants.errorRed,
                    width: 1.5,
                  ),
                ),
                errorText: field.errorText,
                errorStyle: const TextStyle(
                  color: AuthConstants.errorRed,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              child: AnimatedSwitcher(
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    ...previousChildren,
                    ?currentChild,
                  ],
                ),
                child: Text(
                  displayText,
                  key: ValueKey<String>(displayText),
                  style: TextStyle(
                    fontSize: 15,
                    color: selectedAdvisor != null
                        ? AuthConstants.darkText
                        : AuthConstants.mutedText,
                    fontWeight: selectedAdvisor != null
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ),
            ),
          ),
          if (advisorLoadError != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    advisorLoadError!,
                    style: const TextStyle(
                      color: AuthConstants.errorRed,
                      fontSize: 12,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: enabled ? onRetry : null,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ] else if (!loadingAdvisors && advisors.isEmpty) ...[
            const SizedBox(height: 6),
            const Text(
              'No active advisors are currently available. Please contact the Administrator.',
              style: TextStyle(
                color: AuthConstants.errorRed,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AdvisorPickerBody extends StatefulWidget {
  const _AdvisorPickerBody({
    required this.advisors,
    required this.isBottomSheet,
    this.selectedId,
  });

  final List<AdvisorOption> advisors;
  final String? selectedId;
  final bool isBottomSheet;

  @override
  State<_AdvisorPickerBody> createState() => _AdvisorPickerBodyState();
}

class _AdvisorPickerBodyState extends State<_AdvisorPickerBody> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final normalized = _query.trim().toLowerCase();
    final filtered = normalized.isEmpty
        ? widget.advisors
        : widget.advisors
              .where((a) => a.name.toLowerCase().contains(normalized))
              .toList();
    final disableAnimations = MediaQuery.of(context).disableAnimations;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.isBottomSheet) ...[
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: AuthConstants.fieldBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ],
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Select Your Advisor',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AuthConstants.brandNavy,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
                color: AuthConstants.mutedText,
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _searchController,
            autofocus: !widget.isBottomSheet,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Search advisor by name...',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: AuthConstants.pageBackground,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AuthConstants.fieldBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AuthConstants.fieldBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: AuthConstants.primaryBlue,
                  width: 1.6,
                ),
              ),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    ),
            ),
          ),
          const SizedBox(height: 12),
          Flexible(
            child: filtered.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'No matching active advisors found.',
                        style: TextStyle(color: AuthConstants.mutedText),
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final advisor = filtered[index];
                      final selected = advisor.id == widget.selectedId;
                      final row = Material(
                        color: selected
                            ? AuthConstants.primaryBlue.withValues(alpha: 0.08)
                            : AuthConstants.fieldFill,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.pop(context, advisor);
                          },
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minHeight: AuthConstants.minTouchTarget + 4,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 18,
                                    backgroundColor: selected
                                        ? AuthConstants.primaryBlue
                                        : AuthConstants.brandNavy.withValues(
                                            alpha: 0.1,
                                          ),
                                    child: Icon(
                                      Icons.person_outline_rounded,
                                      size: 20,
                                      color: selected
                                          ? Colors.white
                                          : AuthConstants.brandNavy,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      advisor.name,
                                      style: TextStyle(
                                        fontSize: 15,
                                        color: AuthConstants.darkText,
                                        fontWeight: selected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  AnimatedOpacity(
                                    opacity: selected ? 1 : 0,
                                    duration: disableAnimations
                                        ? Duration.zero
                                        : const Duration(milliseconds: 200),
                                    child: AnimatedScale(
                                      scale: selected ? 1 : 0.4,
                                      duration: disableAnimations
                                          ? Duration.zero
                                          : const Duration(milliseconds: 260),
                                      curve: Curves.elasticOut,
                                      child: const Icon(
                                        Icons.check_circle_rounded,
                                        color: AuthConstants.primaryBlue,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );

                      if (disableAnimations) return row;
                      final delay = (index * 35).clamp(0, 210);
                      return TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: Duration(milliseconds: 220 + delay),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, child) => Opacity(
                          opacity: value.clamp(0.0, 1.0),
                          child: Transform.translate(
                            offset: Offset(0, (1 - value) * 10),
                            child: child,
                          ),
                        ),
                        child: row,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
