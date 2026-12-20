import '../../l10n/l10n.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../models/bill_models.dart';
import '../../services/bill_processor.dart';
import '../../theme/person_colors.dart';
import '../../ui/chips/app_chip.dart';
import '../../widgets/edit_item_sheet.dart';
import '../../widgets/unit_selector_sheet.dart';
import 'bill_summary_card.dart';
import 'section_header.dart';
import 'undo_snack_bar.dart';

/// Step 3: one card per item, with a chip per person to assign it.
/// Swipe right to delete an item, left to edit it.
class AssignItemsSection extends StatelessWidget {
  const AssignItemsSection({super.key, required this.controller});

  final BillSplitController controller;

  @override
  Widget build(BuildContext context) {
    final isManual = controller.parsedBill!.source == ScanSource.manual;
    final hint = Theme.of(context).colorScheme.onSurfaceVariant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 40),
        SectionHeader(step: 3, title: context.l10n.assignStep),
        const SizedBox(height: 24),
        if (controller.people.isEmpty &&
            controller.effectiveItems.isNotEmpty) ...[
          Center(
            child: Text(
              context.l10n.addPeopleFirst,
              style: TextStyle(color: hint),
            ),
          ),
          if (isManual) const SizedBox(height: 16),
        ] else if (controller.effectiveItems.isEmpty)
          Center(
            child: Text(
              isManual
                  ? context.l10n.manualBillEmpty
                  : context.l10n.noItemsFound,
              style: TextStyle(color: hint),
              textAlign: TextAlign.center,
            ),
          ),
        // A typed-in bill shows its items as they're added, people or not.
        if (controller.people.isNotEmpty || isManual)
          for (final item in controller.effectiveItems)
            _ItemCard(
              key: ValueKey(item.id),
              controller: controller,
              item: item,
            ),
        if (controller.people.isNotEmpty ||
            isManual ||
            controller.effectiveItems.isEmpty) ...[
          const SizedBox(height: 4),
          Center(
            child: TextButton.icon(
              onPressed: () => showAddItemSheet(context, controller),
              icon: const Icon(Icons.add),
              label: Text(context.l10n.addItem),
            ),
          ),
          const SizedBox(height: 12),
        ],
        BillSummaryCard(controller: controller),
      ],
    );
  }
}

/// Opens the sheet for a new item (one the scan missed, or a typed-in bill's).
void showAddItemSheet(BuildContext context, BillSplitController controller) {
  final bill = controller.parsedBill;
  if (bill == null) return;
  final blank = BillItem(
    id: controller.newItemId(),
    description: '',
    quantity: 1,
    totalPrice: 0,
  );
  HapticFeedback.lightImpact();
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => EditItemSheet(
      item: blank,
      originalItem: blank,
      currency: bill.currency,
      isNew: true,
      onSave: (item) {
        controller.addItem(item);
        HapticFeedback.lightImpact();
      },
    ),
  );
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({super.key, required this.controller, required this.item});

  final BillSplitController controller;
  final BillItem item;

  /// Long descriptions get a smaller font so they fit on the card.
  static double _descriptionFontSize(String description) {
    const base = 22.0;
    final length = description.length;
    if (length <= 30) return base;
    if (length <= 50) return base * 0.95;
    if (length <= 70) return base * 0.9;
    if (length <= 90) return base * 0.85;
    if (length <= 120) return base * 0.8;
    return base * 0.75;
  }

  /// Deletes at once and offers Undo, instead of asking first: deleting is
  /// easy to reverse, and a dialog on every swipe slows people down.
  void _deleteWithUndo(BuildContext context) {
    final snapshot = controller.snapshot();
    controller.deleteItem(item.id);
    HapticFeedback.mediumImpact();
    showUndoSnackBar(
      context,
      message: context.l10n.deletedItem(item.description),
      controller: controller,
      snapshot: snapshot,
    );
  }

  void _showEditSheet(BuildContext context) {
    HapticFeedback.lightImpact();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => EditItemSheet(
        item: item,
        originalItem: controller.originalScannedItem(item.id) ?? item,
        currency: controller.parsedBill!.currency,
        onSave: (updated) {
          controller.editItem(item.id, updated);
          HapticFeedback.lightImpact();
        },
        onPreview: (preview) => controller.editItem(item.id, preview),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currency = controller.parsedBill!.currency;
    final colors = Theme.of(context).colorScheme;
    final isMultiQuantity = item.quantity > 1;
    final isInUnitMode = controller.isInUnitMode(item.id);
    final isEdited = controller.isEdited(item.id);
    final showTip =
        isMultiQuantity && !isInUnitMode && !controller.hasShownLongPressTip;

    return _SwipeToEditOrDelete(
      key: Key('item_${item.id}'),
      onEdit: () => _showEditSheet(context),
      onDelete: () => _deleteWithUndo(context),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.description,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                fontSize: _descriptionFontSize(
                                  item.description,
                                ),
                                color: controller.isDescriptionEdited(item)
                                    ? Colors.orange
                                    : null,
                              ),
                        ),
                        Text(
                          context.l10n.quantityTimesPrice(
                            item.quantity,
                            BillProcessor.formatCurrency(
                              item.totalPrice / item.quantity,
                              currency,
                            ),
                          ),
                          style: TextStyle(
                            fontSize: 12,
                            color: controller.isUnitPriceEdited(item)
                                ? Colors.orange
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    BillProcessor.formatCurrency(item.totalPrice, currency),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: controller.isQuantityOrUnitEdited(item)
                          ? Colors.orange
                          : colors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _PersonChips(controller: controller, item: item),
              if (showTip) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Expanded(child: _LongPressTip()),
                    if (isEdited) ...[
                      const SizedBox(width: 8),
                      const _EditedBadge(),
                    ],
                  ],
                ),
              ] else if (isEdited) ...[
                const SizedBox(height: 12),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [_EditedBadge()],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PersonChips extends StatelessWidget {
  const _PersonChips({required this.controller, required this.item});

  final BillSplitController controller;
  final BillItem item;

  void _showUnitSelector(BuildContext context, String personId) {
    final current = controller.itemById(item.id);
    final person = controller.personById(personId);
    if (current == null || person == null) return;

    final initialUnits = controller.unitsFor(item.id, personId);
    final totalAssigned = controller.totalAssignedUnits(item.id);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 200),
      ),
      builder: (context) => UnitSelectorSheet(
        item: current,
        person: person,
        initialUnits: initialUnits,
        maxUnits: current.quantity - totalAssigned + initialUnits,
        totalAssigned: totalAssigned,
        onAssign: (units) => controller.setUnits(item.id, personId, units),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final people = controller.people;
    final isInUnitMode = controller.isInUnitMode(item.id);
    final costAssignment = controller.costAssignmentFor(item.id);
    final unitAssignment = controller.unitAssignmentFor(item.id);
    final isAllSelected =
        people.isNotEmpty &&
        (isInUnitMode
            ? controller.totalAssignedUnits(item.id) == item.quantity
            : costAssignment.length == people.length);

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        AppChip(
          label: '',
          semanticsLabel: isAllSelected
              ? context.l10n.unassignEveryone(item.description)
              : context.l10n.assignToEveryone(item.description),
          isSelected: isAllSelected,
          variant: AppChipVariant.utility,
          leading: Icon(
            isAllSelected ? Icons.group : Icons.group_outlined,
            size: 20,
            color: isAllSelected ? colors.onSecondary : colors.onSurface,
          ),
          onTap: () => isAllSelected
              ? controller.clearAssignment(item.id)
              : controller.selectAll(item.id),
        ),
        for (final person in people)
          _personChip(
            context,
            person,
            isInUnitMode,
            costAssignment,
            unitAssignment,
          ),
      ],
    );
  }

  Widget _personChip(
    BuildContext context,
    Person person,
    bool isInUnitMode,
    List<String> costAssignment,
    Map<String, int> unitAssignment,
  ) {
    final unitCount = unitAssignment[person.id] ?? 0;
    final isSelected = isInUnitMode
        ? unitCount > 0
        : costAssignment.contains(person.id);
    final colorTheme = PersonColors.getColorTheme(person.color);

    void onTap() {
      if (controller.tapPerson(item.id, person.id)) {
        _showUnitSelector(context, person.id);
      }
    }

    return GestureDetector(
      onLongPress: () {
        if (item.quantity > 1) _showUnitSelector(context, person.id);
      },
      child: AppChip(
        label: isInUnitMode && unitCount > 0
            ? '${person.name} • $unitCount'
            : person.name,
        semanticsLabel: isInUnitMode && unitCount > 0
            ? context.l10n.personUnits(person.name, unitCount, item.quantity)
            : person.name,
        isSelected: isSelected,
        variant: AppChipVariant.tonal,
        backgroundColor: colorTheme['unselected'],
        selectedBackgroundColor: colorTheme['selected'],
        ringColor: colorTheme['ring'],
        onTap: onTap,
        onSelectionChanged: onTap,
      ),
    );
  }
}

/// Swipe toward the end (right in English) to delete, toward the start to
/// edit. The colour behind the card has the card's own rounded shape and
/// says what letting go will do; the phone ticks when the swipe has gone
/// far enough to act, and again if it's pulled back.
class _SwipeToEditOrDelete extends StatefulWidget {
  const _SwipeToEditOrDelete({
    super.key,
    required this.onEdit,
    required this.onDelete,
    required this.child,
  });

  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final Widget child;

  /// The card's corner radius (see the card theme), shared by what's
  /// behind it.
  static const radius = 28.0;

  @override
  State<_SwipeToEditOrDelete> createState() => _SwipeToEditOrDeleteState();
}

class _SwipeToEditOrDeleteState extends State<_SwipeToEditOrDelete> {
  bool _armed = false;

  void _onUpdate(DismissUpdateDetails details) {
    if (details.reached == _armed) return;
    HapticFeedback.selectionClick();
    setState(() => _armed = details.reached);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_SwipeToEditOrDelete.radius),
        child: Dismissible(
          key: ValueKey(widget.key),
          direction: DismissDirection.horizontal,
          dismissThresholds: const {
            DismissDirection.startToEnd: 0.4,
            DismissDirection.endToStart: 0.25,
          },
          onUpdate: _onUpdate,
          background: _SwipeAction(
            color: colors.error,
            foreground: colors.onError,
            icon: Icons.delete_outline,
            label: l10n.deleteAction,
            atStart: true,
            armed: _armed,
          ),
          secondaryBackground: _SwipeAction(
            color: colors.primary,
            foreground: colors.onPrimary,
            icon: Icons.edit_outlined,
            label: l10n.editAction,
            atStart: false,
            armed: _armed,
          ),
          confirmDismiss: (direction) async {
            if (direction == DismissDirection.startToEnd) return true;
            widget.onEdit();
            return false; // Editing never removes the card.
          },
          onDismissed: (_) => widget.onDelete(),
          child: widget.child,
        ),
      ),
    );
  }
}

/// What's behind a card being swiped: an icon and a word saying what
/// letting go will do, which grow a little once the swipe is far enough.
class _SwipeAction extends StatelessWidget {
  const _SwipeAction({
    required this.color,
    required this.foreground,
    required this.icon,
    required this.label,
    required this.atStart,
    required this.armed,
  });

  final Color color;
  final Color foreground;
  final IconData icon;
  final String label;

  /// At the leading edge (left in English, right in Arabic) or the end.
  final bool atStart;
  final bool armed;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: color,
      child: Align(
        alignment: atStart
            ? AlignmentDirectional.centerStart
            : AlignmentDirectional.centerEnd,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: AnimatedScale(
            scale: armed ? 1.15 : 1,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOutBack,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: foreground, size: 26),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EditedBadge extends StatelessWidget {
  const _EditedBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.orange,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        context.l10n.edited,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class _LongPressTip extends StatelessWidget {
  const _LongPressTip();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.info_outline, size: 16, color: colors.onPrimaryContainer),
          const SizedBox(width: 8),
          Text(
            context.l10n.longPressTip,
            style: TextStyle(fontSize: 12, color: colors.onPrimaryContainer),
          ),
        ],
      ),
    );
  }
}
