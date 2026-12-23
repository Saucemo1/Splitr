import 'dart:io';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../l10n/l10n.dart';
import '../../models/bill_models.dart';
import '../../services/bill_processor.dart';
import '../../theme/fruits.dart';
import '../../ui/end_amount.dart';
import '../../ui/paper.dart';
import '../../ui/press_fade.dart';
import '../../ui/slip_dialog.dart';
import '../../ui/text_size.dart';
import '../../widgets/item_editor.dart';
import '../../widgets/unit_selector.dart';
import 'bill_totals.dart';
import 'item_editing.dart';
import 'language_button.dart';
import 'person_face.dart';
import 'receipt_photo.dart';
import 'tips_line.dart';

/// From this many people on, an item shows only who had it, and opens to
/// show everyone.
const compactFrom = 6;

/// The bill as a paper receipt: each item with a circle for everyone and a
/// +, then the totals. Tapping a circle ticks that person on the item or
/// takes them off; + adds someone new who had it. An item nobody is ticked
/// on is shared by everyone, so the bill always adds up. Swiping across a
/// line crosses it out, and tapping its name or price opens it for writing
/// over.
class ReceiptSection extends StatelessWidget {
  const ReceiptSection({
    super.key,
    required this.controller,
    required this.editing,
    required this.onScan,
    required this.onHome,
  });

  final BillSplitController controller;
  final ItemEditing editing;

  /// Scans another receipt, which replaces this one.
  final VoidCallback onScan;

  /// Goes back to the home screen, where bills start.
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final items = controller.billItems;
    final initials = initialsOf(controller);
    final editorOpen = editing.isNew;

    return ReceiptPaper(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          _TopLine(photo: controller.imageFile, onScan: onScan, onHome: onHome),
          const _Rule(),
          if (items.isNotEmpty) ...[
            TipsLine([
              l10n.tapPlusHint,
              l10n.tipShared,
              l10n.tipCrossOut,
              l10n.tipEdit,
              if (items.any((i) => i.quantity > 1)) l10n.longPressTip,
            ]),
            const _Rule(),
          ] else if (!editorOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
              child: Text(
                controller.parsedBill!.source == ScanSource.manual
                    ? l10n.manualBillEmpty
                    : l10n.noItemsFound,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          for (final item in items) ...[
            if (editing.isEditing(item.id))
              _editor(item)
            else
              _ReceiptLine(
                key: ValueKey('item_${item.id}'),
                controller: controller,
                item: item,
                initials: initials,
                onEdit: () {
                  HapticFeedback.lightImpact();
                  editing.edit(item);
                },
              ),
            const _Rule(),
          ],
          if (editorOpen) ...[
            _editor(editing.item!),
            const _Rule(),
          ] else
            Center(
              child: TextButton.icon(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  editing.add(controller);
                },
                icon: const Icon(Icons.add),
                label: Text(l10n.addItem),
              ),
            ),
          const _Rule(),
          BillTotals(controller: controller),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _editor(BillItem item) {
    final isNew = editing.isNew;
    final others = controller.effectiveItems.where((i) => i.id != item.id);
    return ItemEditor(
      key: editing.editorKey,
      item: item,
      originalItem: controller.originalScannedItem(item.id) ?? item,
      currency: controller.parsedBill!.currency,
      isNew: isNew,
      biggestOtherItem: others.isEmpty
          ? null
          : others.map((i) => i.totalPrice).reduce((a, b) => a > b ? a : b),
      onSave: (saved) {
        HapticFeedback.lightImpact();
        editing.close();
        if (isNew) {
          controller.addItem(saved);
        } else {
          controller.editItem(item.id, saved);
        }
      },
      onCancel: editing.close,
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 18),
    child: DashedRule(),
  );
}

/// The receipt's photo if there is one, then a new scan, the way back to the
/// home screen and the language. They keep their places in Arabic, so the
/// globe doesn't move when the language is switched.
class _TopLine extends StatelessWidget {
  const _TopLine({
    required this.photo,
    required this.onScan,
    required this.onHome,
  });

  final File? photo;
  final VoidCallback onScan;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final photo = this.photo;
    final color = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 6, 8),
      child: Row(
        textDirection: TextDirection.ltr,
        children: [
          if (photo != null) ReceiptThumbnail(photo),
          const Spacer(),
          IconButton(
            onPressed: onScan,
            tooltip: context.l10n.scanReceipt,
            color: color,
            icon: const Icon(Icons.photo_camera_outlined),
          ),
          IconButton(
            onPressed: onHome,
            tooltip: context.l10n.home,
            color: color,
            icon: const Icon(Icons.home_outlined),
          ),
          const LanguageButton(),
        ],
      ),
    );
  }
}

/// One item on the receipt.
class _ReceiptLine extends StatefulWidget {
  const _ReceiptLine({
    super.key,
    required this.controller,
    required this.item,
    required this.initials,
    required this.onEdit,
  });

  final BillSplitController controller;
  final BillItem item;
  final Map<String, String> initials;
  final VoidCallback onEdit;

  @override
  State<_ReceiptLine> createState() => _ReceiptLineState();
}

class _ReceiptLineState extends State<_ReceiptLine>
    with SingleTickerProviderStateMixin {
  bool _expanded = false;

  /// How much of the pen stroke shows, 0 to 1.
  late final _ink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    value: _crossed ? 1 : 0,
  );

  /// Whether the ink that shows starts at the left.
  bool _inkFromLeft = true;
  double _dragged = 0;
  bool _pastPoint = false;

  /// How far across a swipe has to go to count.
  static const _enough = 0.3;

  BillSplitController get controller => widget.controller;
  BillItem get item => widget.item;
  bool get _crossed => controller.isCrossedOut(widget.item.id);

  @override
  void didUpdateWidget(_ReceiptLine old) {
    super.didUpdateWidget(old);
    // Crossed out or put back some other way, such as by Undo.
    if (_dragged == 0) _settle();
  }

  @override
  void dispose() {
    _ink.dispose();
    super.dispose();
  }

  void _settle() {
    final to = _crossed ? 1.0 : 0.0;
    if (_ink.value != to || _ink.isAnimating) _ink.animateTo(to);
  }

  void _setCrossed(bool crossed) {
    HapticFeedback.mediumImpact();
    controller.setCrossedOut(item.id, crossed);
    _settle();
  }

  void _dragUpdate(DragUpdateDetails details) {
    _dragged += details.primaryDelta ?? 0;
    final part = _dragged.abs() / context.size!.width;
    // The stroke runs ahead of the finger, whole by two thirds across.
    final stroke = (part * 1.5).clamp(0.0, 1.0);
    _inkFromLeft = (_dragged > 0) != _crossed;
    _ink.value = _crossed ? 1 - stroke : stroke;
    final past = part > _enough;
    if (past != _pastPoint) {
      _pastPoint = past;
      HapticFeedback.selectionClick();
    }
  }

  void _dragEnd(DragEndDetails details) {
    final speed = details.primaryVelocity ?? 0;
    final flung =
        speed.abs() > 700 && speed.sign == _dragged.sign && _dragged.abs() > 40;
    final counts = _pastPoint || flung;
    _dragged = 0;
    _pastPoint = false;
    if (counts) {
      _setCrossed(!_crossed);
    } else {
      _settle();
    }
  }

  void _dragCancel() {
    _dragged = 0;
    _pastPoint = false;
    _settle();
  }

  /// The name marked in the colours of whoever had it.
  Decoration? _marker(List<Person> claimers) {
    if (claimers.isEmpty || _crossed) return null;
    final tints = [
      for (final p in claimers) Color.lerp(Colors.white, personColor(p), 0.25)!,
    ];
    final radius = BorderRadius.circular(5);
    if (tints.length == 1) {
      return BoxDecoration(color: tints.single, borderRadius: radius);
    }
    return BoxDecoration(
      borderRadius: radius,
      gradient: LinearGradient(
        begin: AlignmentDirectional.centerStart,
        end: AlignmentDirectional.centerEnd,
        colors: [
          for (final t in tints) ...[t, t],
        ],
        stops: [
          for (var i = 0; i < tints.length; i++) ...[
            i / tints.length,
            (i + 1) / tints.length,
          ],
        ],
      ),
    );
  }

  Widget _tappable(Widget child) =>
      _crossed ? child : PressFade(onTap: widget.onEdit, child: child);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final currency = controller.parsedBill!.currency;
    final crossed = _crossed;
    final claimers = controller.claimersOf(item.id);
    final compact = controller.people.length >= compactFrom;
    final open = !compact || _expanded;
    final orange = Colors.orange.shade800;
    final edited = controller.isUnitPriceEdited(item);

    // White behind the name and price covers the dots between them.
    final name = _tappable(
      Container(
        color: Colors.white,
        padding: const EdgeInsetsDirectional.only(end: 6),
        child: Container(
          decoration: _marker(claimers),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          child: Semantics(
            container: true,
            button: !crossed,
            customSemanticsActions: {
              CustomSemanticsAction(
                label: crossed ? l10n.putBack : l10n.crossOut,
              ): () =>
                  _setCrossed(!crossed),
            },
            onTap: crossed ? null : widget.onEdit,
            child: Text(
              item.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              semanticsLabel: crossed
                  ? '${item.description}, ${l10n.crossedOut}'
                  : null,
              style: TextStyle(
                fontSize: 17,
                height: 1.25,
                fontWeight: FontWeight.w500,
                color: controller.isDescriptionEdited(item)
                    ? orange
                    : colors.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
    final price = _tappable(
      Container(
        color: Colors.white,
        padding: const EdgeInsetsDirectional.only(start: 8, top: 1),
        child: EndAmount(
          BillProcessor.formatCurrency(item.totalPrice, currency),
          style: TextStyle(
            fontSize: 16.5,
            height: 1.25,
            fontWeight: FontWeight.w700,
            color: edited ? orange : colors.onSurface,
          ),
        ),
      ),
    );
    final lineHeight = MediaQuery.textScalerOf(context).scale(17) * 1.25 + 2;
    final dots = Positioned(
      left: 0,
      right: 0,
      top: 0,
      height: lineHeight * 1.5,
      child: const CustomPaint(
        painter: DashPainter(leaderColor, dash: 2, gap: 3, width: 2),
      ),
    );
    final status = crossed ? null : _status(context);

    final text = Opacity(
      opacity: crossed ? 0.45 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isBigText(context)) ...[
            Align(alignment: AlignmentDirectional.centerStart, child: name),
            Stack(
              children: [
                dots,
                Align(alignment: AlignmentDirectional.centerEnd, child: price),
              ],
            ),
          ] else
            Stack(
              children: [
                dots,
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.topStart,
                        child: name,
                      ),
                    ),
                    price,
                  ],
                ),
              ],
            ),
          if (item.quantity > 1 || status != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Wrap(
                alignment: item.quantity > 1
                    ? WrapAlignment.spaceBetween
                    : WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  if (item.quantity > 1)
                    _tappable(
                      _QuantityTag(
                        l10n.quantityTimesPrice(
                          item.quantity,
                          BillProcessor.formatCurrency(
                            item.totalPrice / item.quantity,
                            currency,
                          ),
                        ),
                        color: edited ? orange : colors.onSurface,
                      ),
                    ),
                  ?status,
                ],
              ),
            ),
        ],
      ),
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // VoiceOver crosses out through the name's actions instead.
      excludeFromSemantics: true,
      onHorizontalDragUpdate: _dragUpdate,
      onHorizontalDragEnd: _dragEnd,
      onHorizontalDragCancel: _dragCancel,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 200),
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 18, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  text,
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: lineHeight,
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _ink,
                        builder: (_, _) => CustomPaint(
                          painter: PenPainter(
                            drawn: _ink.value,
                            fromLeft: _inkFromLeft,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (crossed)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: () => _setCrossed(false),
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    child: Text(l10n.putBack),
                  ),
                )
              else ...[
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 3),
                  child: _PersonCircles(
                    controller: controller,
                    item: item,
                    initials: widget.initials,
                    people: open ? controller.people : claimers,
                    after: compact ? _everyone(context) : null,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Opens the line to show everyone, and closes it again.
  Widget _everyone(BuildContext context) => TextButton(
    key: ValueKey('everyone_${item.id}'),
    onPressed: () {
      HapticFeedback.selectionClick();
      setState(() => _expanded = !_expanded);
    },
    style: TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      minimumSize: const Size(44, 44),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(context.l10n.showEveryone)),
        Icon(_expanded ? Icons.expand_less : Icons.expand_more, size: 18),
      ],
    ),
  );

  /// "Shared" when nobody is ticked, or how many units nobody has yet.
  Widget? _status(BuildContext context) {
    if (controller.people.isEmpty) return null;
    if (controller.isShared(item.id)) {
      return Text(
        context.l10n.shared,
        style: TextStyle(
          fontSize: 13,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      );
    }
    final left = item.quantity - controller.totalAssignedUnits(item.id);
    if (!controller.isInUnitMode(item.id) || left <= 0) return null;
    return Text(
      context.l10n.unassignedUnits(left, item.quantity),
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: Colors.orange.shade900,
      ),
    );
  }
}

/// "2 × 60.00", under the name.
class _QuantityTag extends StatelessWidget {
  const _QuantityTag(this.text, {required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsetsDirectional.only(start: 5),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: const Color(0xFFF1EEFC),
      borderRadius: BorderRadius.circular(7),
    ),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        color: color,
      ),
    ),
  );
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

  showSlip<void>(
    context,
    builder: (context) => UnitSelector(
      item: current,
      person: person,
      initials: initialsOf(controller)[personId] ?? '',
      initialUnits: initialUnits,
      maxUnits: controller.maxUnitsFor(itemId, personId),
      takesFrom: controller.unitsComeFrom(itemId, personId)?.name,
      totalAssigned: totalAssigned,
      onAssign: (units) => controller.setUnits(itemId, personId, units),
    ),
  ).whenComplete(() => controller.dropIfUnused(personId));
}

/// A circle for each of [people], filled for those who had the item, then
/// the +, then [after].
class _PersonCircles extends StatelessWidget {
  const _PersonCircles({
    required this.controller,
    required this.item,
    required this.initials,
    required this.people,
    this.after,
  });

  final BillSplitController controller;
  final BillItem item;
  final Map<String, String> initials;
  final List<Person> people;
  final Widget? after;

  void _tap(BuildContext context, Person person) {
    HapticFeedback.selectionClick();
    if (controller.tapPerson(item.id, person.id)) {
      showUnitSelector(context, controller, item.id, person.id);
    }
  }

  void _add(BuildContext context) {
    HapticFeedback.lightImpact();
    final asksUnits = controller.addPersonTo(item.id, fruitNames(context.l10n));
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
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final person in people)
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
        ?after,
      ],
    );
  }
}

/// One person on one item: their fruit or letters, on their colour when
/// they had it, in an outline of it when they didn't.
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
                child: FaceMark(
                  person: person,
                  initials: letters,
                  size: _size,
                  color: ticked
                      ? Colors.white
                      : Color.lerp(color, Colors.black, 0.12)!,
                  on: ticked ? color : Color.lerp(Colors.white, color, 0.13)!,
                ),
              ),
              if (units > 0)
                PositionedDirectional(
                  end: -5,
                  top: -5,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 20),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: colors.onSurface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$units',
                      textAlign: TextAlign.center,
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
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
