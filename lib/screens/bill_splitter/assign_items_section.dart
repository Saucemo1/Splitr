import '../../l10n/l10n.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../models/bill_models.dart';
import '../../services/bill_processor.dart';
import '../../ui/press_fade.dart';
import '../../widgets/edit_item_sheet.dart';
import '../../widgets/unit_selector_sheet.dart';
import 'bill_summary_card.dart';
import 'person_face.dart';
import 'swipe_actions.dart';
import 'undo_snack_bar.dart';
import '../../ui/text_size.dart';

/// From this many people on, an item shows only who had it, and opens to
/// show everyone.
const compactFrom = 6;

/// The receipt's items, each with a circle for everyone and a +. Tapping a
/// circle ticks that person on the item or takes them off; + adds someone
/// new who had it. An item nobody is ticked on is shared by everyone, so
/// the bill always adds up. Slide an item to edit or delete it.
class AssignItemsSection extends StatelessWidget {
  const AssignItemsSection({super.key, required this.controller});

  final BillSplitController controller;

  @override
  Widget build(BuildContext context) {
    final isManual = controller.parsedBill!.source == ScanSource.manual;
    final hint = Theme.of(context).colorScheme.onSurfaceVariant;
    final items = controller.effectiveItems;
    final initials = initialsOf(controller);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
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
        else
          Text(
            context.l10n.tapPlusHint,
            style: TextStyle(color: hint, fontSize: 13),
          ),
        const SizedBox(height: 10),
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

  @override
  Widget build(BuildContext context) {
    final currency = controller.parsedBill!.currency;
    final colors = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final claimers = controller.claimersOf(item.id);
    final compact = controller.people.length >= compactFrom;
    final open = !compact || _expanded;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SwipeActions(
        key: Key('item_${item.id}'),
        editLabel: l10n.editAction,
        deleteLabel: l10n.deleteAction,
        onEdit: () => _showEditSheet(context),
        onDelete: () => _deleteWithUndo(context),
        child: Card(
          margin: EdgeInsets.zero,
          child: InkWell(
            onTap: compact ? _toggleExpanded : null,
            child: AnimatedSize(
              duration: const Duration(milliseconds: 200),
              alignment: AlignmentDirectional.topCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The name, who had it and the price side by side,
                    // or the name above the other two with big text.
                    _ItemLine(
                      big: isBigText(context),
                      name: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: _descriptionFontSize(item.description),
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
                      who: compact
                          ? _Who(
                              item: item,
                              claimers: claimers,
                              shared: controller.isShared(item.id),
                              initials: widget.initials,
                              expanded: _expanded,
                              onToggle: _toggleExpanded,
                            )
                          : null,
                      price: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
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
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: MediaQuery.sizeOf(context).width * 0.38,
                            ),
                            child: _Status(controller: controller, item: item),
                          ),
                        ],
                      ),
                    ),
                    if (open) ...[
                      const SizedBox(height: 8),
                      _PersonCircles(
                        key: const ValueKey('item-people'),
                        controller: controller,
                        item: item,
                        initials: widget.initials,
                      ),
                      // Units only matter once two people split them.
                      if (item.quantity > 1 &&
                          claimers.length > 1 &&
                          !controller.isInUnitMode(item.id))
                        const _LongPressTip(),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Under an item's price: "Shared" when nobody is ticked, or how many
/// units nobody has yet.
class _Status extends StatelessWidget {
  const _Status({required this.controller, required this.item});

  final BillSplitController controller;
  final BillItem item;

  @override
  Widget build(BuildContext context) {
    if (controller.people.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    if (controller.isShared(item.id)) {
      return Text(
        l10n.shared,
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      );
    }
    final left = item.quantity - controller.totalAssignedUnits(item.id);
    if (!controller.isInUnitMode(item.id) || left <= 0) {
      return const SizedBox.shrink();
    }
    return Text(
      l10n.unassignedUnits(left, item.quantity),
      textAlign: TextAlign.end,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: Colors.orange.shade800,
      ),
    );
  }
}

/// On a compact card: who had the item, and the button that opens it.
class _Who extends StatelessWidget {
  const _Who({
    required this.item,
    required this.claimers,
    required this.shared,
    required this.initials,
    required this.expanded,
    required this.onToggle,
  });

  final BillItem item;
  final List<Person> claimers;
  final bool shared;
  final Map<String, String> initials;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        if (claimers.isNotEmpty)
          FaceStack(people: claimers, initials: initials),
        Semantics(
          container: true,
          button: true,
          expanded: expanded,
          label: l10n.itemNames(
            item.description,
            shared
                ? l10n.sharedByEveryone
                : claimers.map((p) => p.name).join(l10n.listSeparator),
          ),
          excludeSemantics: true,
          onTap: onToggle,
          child: PressFade(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: CircleAvatar(
                radius: 15,
                backgroundColor: colors.primaryContainer,
                child: Icon(
                  expanded ? Icons.close : Icons.add,
                  size: 18,
                  color: colors.primary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Opens the unit picker for one person on one item. Someone the item's +
/// just added goes again if they end up with no units.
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
      maxUnits: controller.maxUnitsFor(itemId, personId),
      takesFrom: controller.unitsComeFrom(itemId, personId)?.name,
      totalAssigned: totalAssigned,
      onAssign: (units) => controller.setUnits(itemId, personId, units),
    ),
  ).whenComplete(() => controller.dropIfUnused(personId));
}

/// Everyone's circle, filled for those who had the item, then the +.
class _PersonCircles extends StatelessWidget {
  const _PersonCircles({
    super.key,
    required this.controller,
    required this.item,
    required this.initials,
  });

  final BillSplitController controller;
  final BillItem item;
  final Map<String, String> initials;

  void _tap(BuildContext context, Person person) {
    HapticFeedback.selectionClick();
    if (controller.tapPerson(item.id, person.id)) {
      showUnitSelector(context, controller, item.id, person.id);
    }
  }

  void _add(BuildContext context) {
    HapticFeedback.lightImpact();
    final asksUnits = controller.addPersonTo(
      item.id,
      context.l10n.personNumber,
    );
    if (asksUnits != null) {
      showUnitSelector(context, controller, item.id, asksUnits);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final claimers = controller.claimersOf(item.id);
    // With every unit given out there's none left for someone new.
    final canAdd =
        !controller.isFull &&
        (!controller.isInUnitMode(item.id) ||
            controller.totalAssignedUnits(item.id) < item.quantity);

    return Wrap(
      spacing: 4,
      runSpacing: 2,
      children: [
        for (final person in controller.people)
          _PersonCircle(
            key: ValueKey('${item.id}_${person.id}'),
            person: person,
            letters: initials[person.id] ?? '',
            ticked: claimers.contains(person),
            units: controller.isInUnitMode(item.id)
                ? controller.unitsFor(item.id, person.id)
                : 0,
            label: controller.unitsFor(item.id, person.id) > 0
                ? l10n.itemNames(
                    item.description,
                    l10n.personUnits(
                      person.name,
                      controller.unitsFor(item.id, person.id),
                      item.quantity,
                    ),
                  )
                : l10n.itemNames(item.description, person.name),
            onTap: () => _tap(context, person),
            onLongPress: item.quantity > 1
                ? () {
                    HapticFeedback.mediumImpact();
                    showUnitSelector(context, controller, item.id, person.id);
                  }
                : null,
          ),
        if (canAdd)
          Semantics(
            container: true,
            button: true,
            label: l10n.addPersonToItem(item.description),
            excludeSemantics: true,
            onTap: () => _add(context),
            child: PressFade(
              key: ValueKey('add_${item.id}'),
              onTap: () => _add(context),
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: CircleAvatar(
                  radius: 20,
                  backgroundColor: colors.primaryContainer,
                  child: Icon(Icons.add, size: 22, color: colors.primary),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// One person on one item: filled when they had it, with their letters or,
/// unnamed, a tick; an outline of their colour when they didn't.
class _PersonCircle extends StatelessWidget {
  const _PersonCircle({
    super.key,
    required this.person,
    required this.letters,
    required this.ticked,
    required this.units,
    required this.label,
    required this.onTap,
    required this.onLongPress,
  });

  final Person person;
  final String letters;
  final bool ticked;

  /// How many units they had, when the item is split by units.
  final int units;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  static const _size = 40.0;

  @override
  Widget build(BuildContext context) {
    final color = personColor(person);
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      button: true,
      selected: ticked,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      onLongPress: onLongPress,
      child: PressFade(
        onTap: onTap,
        onLongPress: onLongPress,
        // 46 points to tap around a 40-point circle.
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: _size,
                height: _size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ticked
                      ? color
                      : Color.lerp(colors.surface, color, 0.13),
                  border: Border.all(color: color, width: 2.5),
                ),
                child: letters.isNotEmpty
                    ? FaceLetters(
                        letters,
                        size: _size,
                        color: ticked
                            ? Colors.white
                            : Color.lerp(color, Colors.black, 0.45)!,
                      )
                    : ticked
                    ? const Icon(Icons.check, size: 20, color: Colors.white)
                    : null,
              ),
              if (units > 0)
                PositionedDirectional(
                  end: -3,
                  bottom: -3,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: color, width: 1.5),
                    ),
                    child: Text(
                      '$units',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// How to split an item's units, once more than one person had it.
class _LongPressTip extends StatelessWidget {
  const _LongPressTip();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        context.l10n.longPressTip,
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// An item's name, who had it (on a compact card) and its price: side by
/// side, or with big text the name on its own line above the other two.
class _ItemLine extends StatelessWidget {
  const _ItemLine({
    required this.big,
    required this.name,
    required this.who,
    required this.price,
  });

  final bool big;
  final Widget name;
  final Widget? who;
  final Widget price;

  @override
  Widget build(BuildContext context) {
    final who = this.who;
    return big
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              name,
              const SizedBox(height: 6),
              Row(
                children: [
                  if (who != null) Flexible(child: _fitted(who)),
                  const SizedBox(width: 10),
                  const Spacer(),
                  price,
                ],
              ),
            ],
          )
        : Row(
            crossAxisAlignment: who == null
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              // The name keeps most of the row; a huge price shrinks to fit
              // instead of squeezing it.
              Expanded(child: name),
              if (who != null) ...[
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.3,
                  ),
                  child: _fitted(who),
                ),
              ],
              const SizedBox(width: 10),
              price,
            ],
          );
  }

  /// The faces shrink to fit rather than push the price out.
  Widget _fitted(Widget child) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: child,
  );
}
