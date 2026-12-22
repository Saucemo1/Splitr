import '../l10n/l10n.dart';

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/bill_models.dart';
import '../screens/bill_splitter/person_face.dart';
import '../theme/app_theme.dart';
import '../ui/slip_dialog.dart';

/// Pop-up for giving one person a number of units of an item.
class UnitSelector extends StatefulWidget {
  final BillItem item;
  final Person person;

  /// The letters on the person's circle; empty for their fruit.
  final String initials;
  final int initialUnits;
  final int maxUnits;
  final int totalAssigned;

  /// Whose units are used once nobody's are left; null when that's unclear.
  final String? takesFrom;
  final ValueChanged<int> onAssign;

  const UnitSelector({
    super.key,
    required this.item,
    required this.person,
    required this.initials,
    required this.initialUnits,
    required this.maxUnits,
    required this.totalAssigned,
    this.takesFrom,
    required this.onAssign,
  });

  @override
  State<UnitSelector> createState() => _UnitSelectorState();
}

class _UnitSelectorState extends State<UnitSelector> {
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

  /// A long name would push the buttons off the slip.
  static String _short(String name) {
    final letters = name.characters;
    return letters.length <= 50 ? name : '${letters.take(49)}…';
  }

  void handleAssign() {
    widget.onAssign(localUnits);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final left =
        widget.item.quantity -
        widget.totalAssigned +
        widget.initialUnits -
        localUnits;
    final takesFrom = widget.takesFrom;
    final canTake = localUnits > 0;
    final canAdd = localUnits < widget.maxUnits;

    return SlipDialog(
      title: l10n.howManyHad(widget.person.name),
      text: l10n.unitsOnBill(
        // Kept apart, so an Arabic name doesn't move the number.
        '\u2068${_short(widget.item.description)}\u2069',
        widget.item.quantity,
      ),
      action: l10n.done,
      onAction: handleAssign,
      other: l10n.cancel,
      onOther: () => Navigator.pop(context),
      child: Column(
        children: [
          PersonFace(
            person: widget.person,
            initials: widget.initials,
            size: 52,
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _HoldableButton(
                icon: Icons.remove,
                onPressed: canTake ? () => updateUnits(-1) : null,
                onHoldStart: () => _startHold(-1),
                onHoldEnd: _stopHold,
              ),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 88),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$localUnits',
                      style: const TextStyle(
                        fontSize: 38,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
              _HoldableButton(
                icon: Icons.add,
                onPressed: canAdd ? () => updateUnits(1) : null,
                onHoldStart: () => _startHold(1),
                onHoldEnd: _stopHold,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            left > 0
                ? l10n.unitsLeft(left)
                : left < 0 && takesFrom != null
                ? l10n.unitsTakenFrom(-left, takesFrom)
                : l10n.noUnitsLeft,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// A round button that keeps counting while it's held.
class _HoldableButton extends StatefulWidget {
  final VoidCallback? onPressed;
  final VoidCallback? onHoldStart;
  final VoidCallback? onHoldEnd;
  final IconData icon;

  const _HoldableButton({
    required this.onPressed,
    this.onHoldStart,
    this.onHoldEnd,
    required this.icon,
  });

  @override
  State<_HoldableButton> createState() => _HoldableButtonState();
}

class _HoldableButtonState extends State<_HoldableButton> {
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
    final colors = Theme.of(context).colorScheme;
    final enabled = widget.onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.icon == Icons.add
          ? context.l10n.oneMore
          : context.l10n.oneLess,
      onTap: widget.onPressed,
      excludeSemantics: true,
      child: GestureDetector(
        onTapDown: _onTapDown,
        onTapUp: _onTapUp,
        onTapCancel: _onTapCancel,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: !enabled
                ? colors.surfaceContainerHighest
                : _isPressed
                ? colors.outline
                : colors.primaryContainer,
          ),
          child: Icon(
            widget.icon,
            size: 24,
            color: enabled
                ? AppTheme.textPurple
                : colors.onSurfaceVariant.withValues(alpha: 0.38),
          ),
        ),
      ),
    );
  }
}
