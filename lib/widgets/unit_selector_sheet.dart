import '../l10n/l10n.dart';

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/bill_models.dart';
import '../theme/person_colors.dart';
import '../ui/chips/app_chip.dart';

/// Bottom sheet for giving one person a number of units of an item.
class UnitSelectorSheet extends StatefulWidget {
  final BillItem item;
  final Person person;
  final int initialUnits;
  final int maxUnits;
  final int totalAssigned;

  /// Whose units are used once nobody's are left; null when that's unclear.
  final String? takesFrom;
  final ValueChanged<int> onAssign;

  const UnitSelectorSheet({
    super.key,
    required this.item,
    required this.person,
    required this.initialUnits,
    required this.maxUnits,
    required this.totalAssigned,
    this.takesFrom,
    required this.onAssign,
  });

  @override
  State<UnitSelectorSheet> createState() => _UnitSelectorSheetState();
}

class _UnitSelectorSheetState extends State<UnitSelectorSheet> {
  late int localUnits;
  Timer? _holdTimer;
  int _holdDuration = 0;
  bool _isAccelerating = false;

  @override
  void initState() {
    super.initState();
    localUnits = widget.initialUnits;
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  void updateUnits(int delta) {
    setState(() {
      localUnits = (localUnits + delta).clamp(0, widget.maxUnits);
    });
    // Only provide haptic feedback for single taps, not during hold
    if (_holdTimer == null) {
      HapticFeedback.lightImpact();
    }
  }

  void _startHold(int delta) {
    _holdTimer?.cancel();
    _holdDuration = 0;
    _isAccelerating = false;

    // Initial update
    updateUnits(delta);

    // Start with slow updates, then accelerate
    _scheduleNextHoldUpdate(delta);
  }

  void _scheduleNextHoldUpdate(int delta) {
    if (_holdTimer?.isActive == true) return;

    // Calculate delay and units based on hold duration - 3 speeds only
    Duration delay;
    int unitsToUpdate;

    if (_holdDuration < 3) {
      // Slow phase: 500ms delay, 1 unit (500ms-1.5s)
      delay = const Duration(milliseconds: 500);
      unitsToUpdate = 1;
    } else if (_holdDuration < 7) {
      // Medium phase: 150ms delay, 2 units (1.5s-3.5s)
      delay = const Duration(milliseconds: 150);
      unitsToUpdate = 2;
    } else {
      // Fast phase: 50ms delay, 5 units (3.5s+)
      delay = const Duration(milliseconds: 50);
      unitsToUpdate = 5;
    }

    _holdTimer = Timer(delay, () {
      _holdDuration++;

      // Update acceleration state
      if (_holdDuration >= 5 && !_isAccelerating) {
        setState(() {
          _isAccelerating = true;
        });
      }

      // Update units
      for (int i = 0; i < unitsToUpdate; i++) {
        updateUnits(delta);
      }

      // Provide haptic feedback during acceleration
      if (_isAccelerating && _holdDuration % 5 == 0) {
        HapticFeedback.lightImpact();
      }

      // Schedule next update
      _scheduleNextHoldUpdate(delta);
    });
  }

  void _stopHold() {
    _holdTimer?.cancel();
    _holdTimer = null;
    _holdDuration = 0;
    setState(() {
      _isAccelerating = false;
    });
  }

  void handleAssign() {
    widget.onAssign(localUnits);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final left =
        widget.item.quantity -
        widget.totalAssigned +
        widget.initialUnits -
        localUnits;
    final remainingUnits = left < 0 ? 0 : left;
    final takesFrom = widget.takesFrom;

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      // Scrolls when large text makes it taller than the screen.
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header with close button
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const SizedBox(width: 48), // Spacer to center the title
                Expanded(
                  child: Text(
                    context.l10n.assignUnits,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: Colors.black,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                  style: IconButton.styleFrom(
                    backgroundColor: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    foregroundColor: Theme.of(context)
                        .colorScheme
                        .onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              context.l10n.unassignedUnits(
                remainingUnits,
                widget.item.quantity,
              ),
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 14,
              ),
            ),
            if (remainingUnits > 0) ...[
              const SizedBox(height: 4),
              Text(
                context.l10n.remainingUnits(remainingUnits),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ] else ...[
              const SizedBox(height: 4),
              Text(
                left < 0 && takesFrom != null
                    ? context.l10n.unitsTakenFrom(-left, takesFrom)
                    : context.l10n.allUnitsAssigned,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: left < 0
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.error,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            const SizedBox(height: 24),

            // Person chip (matching main UI styling)
            Center(
              child: AppChip(
                label: widget.person.name,
                isSelected: true, // Always selected in modal to show it's the active person
                variant: AppChipVariant.tonal,
                backgroundColor: PersonColors.getColorTheme(
                  widget.person.color,
                )['unselected'],
                selectedBackgroundColor: PersonColors.getColorTheme(
                  widget.person.color,
                )['selected'],
                ringColor: PersonColors.getColorTheme(
                  widget.person.color,
                )['ring'],
                onTap: () {}, // No action needed in modal
                onSelectionChanged: () {}, // No action needed in modal
              ),
            ),
            const SizedBox(height: 32),

            // Unit counter with enhanced design
            Container(
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outline
                      .withValues(alpha: 0.2),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: _HoldableIconButton(
                      onPressed: localUnits > 0 ? () => updateUnits(-1) : null,
                      onHoldStart: localUnits > 0 ? () => _startHold(-1) : null,
                      onHoldEnd: _stopHold,
                      icon: const Icon(Icons.remove, size: 20),
                      style: IconButton.styleFrom(
                        backgroundColor: localUnits > 0
                            ? Theme.of(context).colorScheme.errorContainer
                            : Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                        foregroundColor: localUnits > 0
                            ? Theme.of(context).colorScheme.onErrorContainer
                            : Theme.of(context).colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.38),
                        minimumSize: const Size(44, 44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.primary
                            .withValues(alpha: 0.3),
                        width: 2,
                      ),
                    ),
                    child: Text(
                      localUnits.toString(),
                      style: Theme.of(context).textTheme.headlineLarge
                          ?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context)
                                .colorScheme
                                .onPrimaryContainer,
                          ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Flexible(
                    child: _HoldableIconButton(
                      onPressed: localUnits < widget.maxUnits
                          ? () => updateUnits(1)
                          : null,
                      onHoldStart: localUnits < widget.maxUnits
                          ? () => _startHold(1)
                          : null,
                      onHoldEnd: _stopHold,
                      icon: const Icon(Icons.add, size: 20),
                      style: IconButton.styleFrom(
                        backgroundColor: localUnits < widget.maxUnits
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                        foregroundColor: localUnits < widget.maxUnits
                            ? Theme.of(context).colorScheme.onPrimary
                            : Theme.of(context).colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.38),
                        minimumSize: const Size(44, 44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Assign button (full width)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: handleAssign,
                icon: const Icon(Icons.check, size: 18),
                label: Text(context.l10n.assign),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HoldableIconButton extends StatefulWidget {
  final VoidCallback? onPressed;
  final VoidCallback? onHoldStart;
  final VoidCallback? onHoldEnd;
  final Widget icon;
  final ButtonStyle? style;

  const _HoldableIconButton({
    required this.onPressed,
    this.onHoldStart,
    this.onHoldEnd,
    required this.icon,
    this.style,
  });

  @override
  State<_HoldableIconButton> createState() => _HoldableIconButtonState();
}

class _HoldableIconButtonState extends State<_HoldableIconButton> {
  bool _isPressed = false;
  bool _held = false;
  Timer? _holdTimer;

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  void _onTapDown(TapDownDetails details) {
    if (widget.onPressed != null) {
      setState(() {
        _isPressed = true;
      });

      _held = false;
      // Start hold timer after 500ms
      _holdTimer = Timer(const Duration(milliseconds: 500), () {
        if (_isPressed && widget.onHoldStart != null) {
          _held = true;
          widget.onHoldStart!();
        }
      });
    }
  }

  void _onTapUp(TapUpDetails details) {
    _onTapEnd(tapped: !_held);
  }

  void _onTapCancel() {
    _onTapEnd(tapped: false);
  }

  void _onTapEnd({required bool tapped}) {
    _holdTimer?.cancel();

    if (_isPressed) {
      setState(() {
        _isPressed = false;
      });

      if (widget.onHoldEnd != null) {
        widget.onHoldEnd!();
      }

      // A hold has already changed the units; sliding off changes nothing.
      if (tapped && widget.onPressed != null) {
        widget.onPressed!();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTapCancel: _onTapCancel,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        transform: Matrix4.identity()
          ..scaleByDouble(
            _isPressed ? 0.95 : 1.0,
            _isPressed ? 0.95 : 1.0,
            _isPressed ? 0.95 : 1.0,
            1.0,
          ),
        child: IconButton(
          onPressed: null, // Handled by GestureDetector
          icon: widget.icon,
          style: widget.style,
        ),
      ),
    );
  }
}
