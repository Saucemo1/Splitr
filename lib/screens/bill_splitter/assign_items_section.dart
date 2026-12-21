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
import 'person_face.dart';
import 'undo_snack_bar.dart';

/// The receipt's items. Each says who had it: faces, or "Shared" when
/// nobody has claimed it, so the bill always adds up. With faces picked
/// above, a tap marks an item as theirs; with nobody picked, a tap opens the
/// item to show every name and change who had it. Swipe toward the end to
/// delete an item, toward the start to edit it.
class AssignItemsSection extends StatelessWidget {
  const AssignItemsSection({super.key, required this.controller});

  final BillSplitController controller;

  @override
  Widget build(BuildContext context) {
    final isManual = controller.parsedBill!.source == ScanSource.manual;
    final hint = Theme.of(context).colorScheme.onSurfaceVariant;
    final items = controller.effectiveItems;
    final initials = initialsFor(controller.people);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 28),
        Text(
          context.l10n.items,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Text(
                isManual
                    ? context.l10n.manualBillEmpty
                    : context.l10n.noItemsFound,
                style: TextStyle(color: hint),
                textAlign: TextAlign.center,
              ),
            ),
          )
        else if (controller.people.length >= 2 &&
            controller.selectedPeople.isEmpty)
          Text(
            context.l10n.pickPeopleHint,
            style: TextStyle(color: hint, fontSize: 13),
          ),
        const SizedBox(height: 12),
        for (final item in items)
          _ItemCard(
            key: ValueKey(item.id),
            controller: controller,
            item: item,
            initials: initials,
          ),
        Center(
          child: TextButton.icon(
            onPressed: () => showAddItemSheet(context, controller),
            icon: const Icon(Icons.add),
            label: Text(context.l10n.addItem),
          ),
        ),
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
      biggestOtherItem: _biggestItem(bill.items),
      onSave: (item) {
        controller.addItem(item);
        HapticFeedback.lightImpact();
      },
    ),
  );
}

/// The biggest line total among [items], or null if there are none.
double? _biggestItem(Iterable<BillItem> items) => items.isEmpty
    ? null
    : items.map((i) => i.totalPrice).reduce((a, b) => a > b ? a : b);

class _ItemCard extends StatefulWidget {
  const _ItemCard({
    super.key,
    required this.controller,
    required this.item,
    required this.initials,
  });

  final BillSplitController controller;
  final BillItem item;
  final Map<String, String> initials;

  @override
  State<_ItemCard> createState() => _ItemCardState();
}

class _ItemCardState extends State<_ItemCard> {
  bool _expanded = false;

  BillSplitController get controller => widget.controller;
  BillItem get item => widget.item;

  /// Long descriptions get a smaller font so they fit.
  static double _descriptionFontSize(String description) {
    const base = 17.0;
    final length = description.length;
    if (length <= 30) return base;
    if (length <= 60) return base * 0.92;
    if (length <= 90) return base * 0.85;
    return base * 0.78;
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
        biggestOtherItem: _biggestItem(
          controller.parsedBill!.items.where((i) => i.id != item.id),
        ),
        onSave: (updated) {
          controller.editItem(item.id, updated);
          HapticFeedback.lightImpact();
        },
        onPreview: (preview) => controller.editItem(item.id, preview),
      ),
    );
  }

  void _toggleExpanded() {
    HapticFeedback.selectionClick();
    setState(() => _expanded = !_expanded);
  }

  void _onTap() {
    if (controller.claim(item.id)) {
      HapticFeedback.selectionClick();
    } else {
      _toggleExpanded();
    }
  }

  /// Hold an item with several units to split it by units: straight to
  /// the picked person's units when one is picked, otherwise open it.
  void _onLongPress(BuildContext context) {
    final picked = controller.selectedPeople;
    if (item.quantity > 1 && picked.length == 1) {
      HapticFeedback.mediumImpact();
      showUnitSelector(context, controller, item.id, picked.single.id);
    } else if (!_expanded) {
      _toggleExpanded();
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = controller.parsedBill!.currency;
    final colors = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final claimers = controller.claimersOf(item.id);
    final picked = controller.selectedPeople;
    final pickedHaveIt =
        picked.isNotEmpty && picked.every((p) => claimers.contains(p));
    final tint = pickedHaveIt
        ? PersonColors.getColorTheme(picked.first.color)['unselected']
        : null;
    final isEdited = controller.isEdited(item.id);
    final unpaid = controller.isUnassigned(item.id);
    final names = claimers.isEmpty
        ? l10n.sharedByEveryone
        : [
            for (final p in claimers)
              controller.isInUnitMode(item.id)
                  ? '${p.name} ×${controller.unitsFor(item.id, p.id)}'
                  : p.name,
          ].join(l10n.listSeparator);

    return _SwipeToEditOrDelete(
      key: Key('item_${item.id}'),
      onEdit: () => _showEditSheet(context),
      onDelete: () => _deleteWithUndo(context),
      child: Card(
        margin: EdgeInsets.zero,
        color: tint,
        child: InkWell(
          onTap: _onTap,
          onLongPress: () => _onLongPress(context),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: AlignmentDirectional.topCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      // The name keeps most of the row; a huge price
                      // shrinks to fit instead of squeezing it.
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: _descriptionFontSize(
                                  item.description,
                                ),
                                fontWeight: FontWeight.w600,
                                color: controller.isDescriptionEdited(item)
                                    ? Colors.orange
                                    : null,
                              ),
                            ),
                            if (item.quantity > 1)
                              Text(
                                l10n.quantityTimesPrice(
                                  item.quantity,
                                  BillProcessor.formatCurrency(
                                    item.totalPrice / item.quantity,
                                    currency,
                                  ),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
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
                      const SizedBox(width: 8),
                      Semantics(
                        button: true,
                        label: l10n.itemNames(item.description, names),
                        excludeSemantics: true,
                        onTap: _toggleExpanded,
                        child: GestureDetector(
                          // The faces always open the item, even while
                          // people are picked, to see every name.
                          onTap: _toggleExpanded,
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: claimers.isEmpty
                                ? _SharedPill(warning: unpaid)
                                : FaceStack(
                                    people: claimers,
                                    initials: widget.initials,
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * 0.38,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerEnd,
                          child: Text(
                            BillProcessor.formatCurrency(
                              item.totalPrice,
                              currency,
                            ),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: controller.isQuantityOrUnitEdited(item)
                                  ? Colors.orange
                                  : colors.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_expanded) ...[
                    const SizedBox(height: 12),
                    Text(
                      l10n.whoHadIt,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(names, style: const TextStyle(fontSize: 14)),
                    const SizedBox(height: 12),
                    _PersonChips(controller: controller, item: item),
                    if (item.quantity > 1 &&
                        !controller.isInUnitMode(item.id)) ...[
                      const SizedBox(height: 10),
                      const _LongPressTip(),
                    ],
                  ],
                  if (isEdited) ...[
                    const SizedBox(height: 8),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [_EditedBadge()],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Nobody has claimed the item, so everyone pays for it; amber when units
/// of it are still unpaid.
class _SharedPill extends StatelessWidget {
  const _SharedPill({required this.warning});

  final bool warning;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: warning ? Colors.orange.shade50 : colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.groups_outlined,
            size: 14,
            color: warning ? Colors.orange.shade800 : colors.onSurfaceVariant,
          ),
          const SizedBox(width: 4),
          Text(
            context.l10n.shared,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: warning ? Colors.orange.shade800 : colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens the unit picker for one person on one item.
void showUnitSelector(
  BuildContext context,
  BillSplitController controller,
  String itemId,
  String personId,
) {
  final current = controller.itemById(itemId);
  final person = controller.personById(personId);
  if (current == null || person == null) return;

  final initialUnits = controller.unitsFor(itemId, personId);
  final totalAssigned = controller.totalAssignedUnits(itemId);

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
      onAssign: (units) => controller.setUnits(itemId, personId, units),
    ),
  );
}

class _PersonChips extends StatelessWidget {
  const _PersonChips({required this.controller, required this.item});

  final BillSplitController controller;
  final BillItem item;

  void _showUnitSelector(BuildContext context, String personId) =>
      showUnitSelector(context, controller, item.id, personId);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final people = controller.people;
    final isInUnitMode = controller.isInUnitMode(item.id);
    final costAssignment = controller.costAssignmentFor(item.id);
    final unitAssignment = controller.unitAssignmentFor(item.id);
    // Nobody claimed is everyone sharing.
    final isAllSelected = people.isNotEmpty && controller.isShared(item.id);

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
          onTap: () => controller.selectAll(item.id),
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
