import '../../l10n/l10n.dart';

import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../models/bill_models.dart';
import '../../services/bill_processor.dart';
import '../../services/recent_names.dart';
import 'face_tile.dart';
import 'person_face.dart';
import 'undo_snack_bar.dart';
import '../../ui/press_fade.dart';
import '../../ui/text_size.dart';

/// "Who's splitting?": a sideways strip of faces that holds any size of
/// group. Tap faces to pick who you're assigning for, then tap items below.
/// Names are optional: + adds the next numbered person (P2, P3…), holding +
/// types a name, and holding a face names it. Names from earlier bills sit
/// after the + as dotted faces; hold one to edit it or stop suggesting it.
class PeopleSection extends StatefulWidget {
  const PeopleSection({
    super.key,
    required this.controller,
    required this.recentNames,
    this.stripKey,
  });

  /// Marks the strip of faces, so the screen can tell when it has scrolled
  /// away and pin the slim bar instead.
  final Key? stripKey;

  final BillSplitController controller;
  final RecentNames recentNames;

  @override
  State<PeopleSection> createState() => PeopleSectionState();
}

class PeopleSectionState extends State<PeopleSection> {
  List<String> _recent = [];

  /// Ticks when the saved names change, so the pinned copy of the card
  /// redraws too.
  final saved = ValueNotifier<int>(0);

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    saved.value++;
  }

  /// The faces' sideways position, shared by the card in place and its
  /// pinned copy: sliding one moves the other, and the pinned copy opens
  /// where the card was.
  late final _strip = ScrollController()..addListener(_syncPinned);
  late final _pinnedStrip = _FollowingController(_strip)
    ..addListener(_syncInPlace);
  bool _syncing = false;

  void _syncPinned() => _follow(_strip, _pinnedStrip);
  void _syncInPlace() => _follow(_pinnedStrip, _strip);

  void _follow(ScrollController from, ScrollController to) {
    if (_syncing || !from.hasClients || !to.hasClients) return;
    if ((to.offset - from.offset).abs() < 0.5) return;
    _syncing = true;
    to.jumpTo(
      from.offset.clamp(
        to.position.minScrollExtent,
        to.position.maxScrollExtent,
      ),
    );
    _syncing = false;
  }

  @override
  void dispose() {
    _strip.dispose();
    _pinnedStrip.dispose();
    saved.dispose();
    super.dispose();
  }

  BillSplitController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    widget.recentNames.load().then((names) {
      if (mounted) setState(() => _recent = names);
    });
  }

  /// Saved names not already in the group, newest first.
  List<String> _suggestions() => [
    for (final name in _recent)
      if (!_c.people.any((p) => p.name.toLowerCase() == name.toLowerCase()))
        name,
  ];

  void _remember(String name) {
    widget.recentNames.remember(name);
    setState(() {
      _recent = [
        name,
        ..._recent.where((n) => n.toLowerCase() != name.toLowerCase()),
      ];
    });
  }

  /// The + tile: the next numbered person, at once.
  void addNumbered() {
    if (_c.addNumbered(context.l10n.personNumber)) {
      HapticFeedback.lightImpact();
    }
  }

  /// Holding +: type a name. The sheet stays open for the next one.
  void startAdding() {
    HapticFeedback.selectionClick();
    final l10n = context.l10n;
    _openNameSheet(
      title: l10n.addSomeone,
      hint: l10n.personNameHint,
      keepOpen: true,
      onName: (name) {
        if (!_c.addPerson(name)) return false;
        HapticFeedback.lightImpact();
        _remember(name.trim());
        return true;
      },
    );
  }

  /// Holding a face: name them (or rename), or remove them.
  void _name(Person person) {
    HapticFeedback.selectionClick();
    final l10n = context.l10n;
    _openNameSheet(
      title: l10n.nameSomeone(person.name),
      hint: l10n.nameOptional,
      initial: _c.isPlaceholder(person.id) ? '' : person.name,
      keepOpen: false,
      onName: (name) {
        if (name.trim() == person.name) return true;
        if (!_c.renamePerson(person.id, name)) return false;
        _remember(name.trim());
        return true;
      },
      removeLabel: l10n.removeFromGroup(person.name),
      onRemove: () => _removePerson(person),
    );
  }

  void _openNameSheet({
    required String title,
    required String hint,
    required bool keepOpen,
    required bool Function(String name) onName,
    String initial = '',
    String? removeLabel,
    VoidCallback? onRemove,
  }) {
    _c.clearAddPersonError();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => ListenableBuilder(
        listenable: _c,
        builder: (sheetContext, _) => _NameSheet(
          title: title,
          hint: hint,
          initial: initial,
          keepOpen: keepOpen,
          error: _c.addPersonError == null
              ? null
              : sheetContext.l10n.duplicateName,
          suggestions: _suggestions(),
          onName: onName,
          onEdited: _c.clearAddPersonError,
          removeLabel: removeLabel,
          onRemove: onRemove,
        ),
      ),
    ).whenComplete(_c.clearAddPersonError);
  }

  /// Holding a dotted face: edit the saved name, or stop suggesting it.
  void _editSaved(String name) {
    HapticFeedback.selectionClick();
    final l10n = context.l10n;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _NameSheet(
        title: l10n.editSavedName,
        hint: l10n.personNameHint,
        initial: name,
        keepOpen: false,
        suggestions: const [],
        onName: (to) {
          final next = to.trim();
          if (next.isNotEmpty && next != name) {
            widget.recentNames.rename(name, next);
            setState(() => _recent = renamedIn(_recent, name, next));
          }
          return true;
        },
        removeLabel: l10n.forgetSavedName,
        onRemove: () {
          widget.recentNames.forget(name);
          setState(
            () => _recent = [
              for (final n in _recent)
                if (n.toLowerCase() != name.toLowerCase()) n,
            ],
          );
        },
      ),
    );
  }

  void _addSaved(String name) {
    if (!_c.addPerson(name)) return;
    HapticFeedback.lightImpact();
    _remember(name);
  }

  void _removePerson(Person person) {
    final snapshot = _c.snapshot();
    _c.removePerson(person.id);
    HapticFeedback.mediumImpact();
    showUndoSnackBar(
      context,
      message: context.l10n.removedPerson(person.name),
      controller: _c,
      snapshot: snapshot,
    );
  }

  void _showPeople() {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => ListenableBuilder(
        listenable: _c,
        builder: (sheetContext, _) => _PeopleSheet(
          controller: _c,
          onRenamed: _remember,
          onRemove: (person) {
            Navigator.of(sheetContext).pop();
            _removePerson(person);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      KeyedSubtree(key: widget.stripKey, child: buildCard(context));

  /// The card: "Who's splitting?" with the count, the faces with their
  /// shares, the +, the dotted saved names and the hint line. Pinned under
  /// the app bar the same card is drawn with [fold] going from 0 to 1 as
  /// the page scrolls, folding away the title line and the names.
  /// Room above and below the faces for the selection ring, which
  /// [PersonFace] draws 6 points outside the face; the strip clips.
  static const _ringRoom = 7.0;

  Widget buildCard(
    BuildContext context, {
    double fold = 0,
    bool pinned = false,
  }) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final people = _c.people;
    final initials = initialsFor(people);
    final shown = 1 - fold.clamp(0.0, 1.0);
    // Names and shares under the faces stop growing at faceTextScale.
    final scale = MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: faceTextScale);
    final big = isBigText(context);
    final title = Text(
      l10n.whosSplitting,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.w700),
    );
    final hasShares = people.length >= 2 && _c.parsedBill != null;
    const face = 36.0;
    // Face, gap, name (folding) and share, plus room for the ring.
    final stripHeight =
        face +
        faceLabelGap +
        scale.scale(17) * shown +
        (hasShares ? scale.scale(17) : 0) +
        2 * _ringRoom;

    return Container(
      // Faces slide edge to edge inside the card, never over its border.
      padding: const EdgeInsets.only(top: 10, bottom: 8),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outline),
        boxShadow: fold > 0
            ? const [
                BoxShadow(
                  color: Color(0x24281E5A),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FoldAway(
            shown: shown,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              // With big text the count goes under the title.
              child: Flex(
                direction: big ? Axis.vertical : Axis.horizontal,
                mainAxisSize: big ? MainAxisSize.min : MainAxisSize.max,
                crossAxisAlignment: big
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.center,
                spacing: big ? 6 : 0,
                children: [
                  big ? title : Expanded(child: title),
                  if (people.isNotEmpty)
                    _PillButton(
                      icon: Icons.people_outline,
                      label: l10n.peopleCount(people.length),
                      onPressed: _showPeople,
                    ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: stripHeight,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: scale),
              child: ShaderMask(
                // Faces fade out at the card's sides as they slide, which
                // also hints that there are more.
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => LinearGradient(
                  colors: const [
                    Color(0x00000000),
                    Color(0xFF000000),
                    Color(0xFF000000),
                    Color(0x00000000),
                  ],
                  stops: [0, 12 / bounds.width, 1 - 12 / bounds.width, 1],
                ).createShader(bounds),
                child: ListView(
                  controller: pinned ? _pinnedStrip : _strip,
                  scrollDirection: Axis.horizontal,
                  // Room for the selection ring, and lined up with the title.
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: _ringRoom,
                  ),
                  children: [
                    for (final person in people)
                      FaceTile(
                        key: ValueKey(person.id),
                        person: person,
                        initials: initials[person.id]!,
                        selected: _c.isSelected(person.id),
                        dimmed:
                            _c.selectedPeople.isNotEmpty &&
                            !_c.isSelected(person.id),
                        share: shareTextOf(_c, person.id, l10n: context.l10n),
                        shareSpoken: shareTextOf(_c, person.id),
                        onTap: () => _c.toggleSelected(person.id),
                        onLongPress: () => _name(person),
                        faceSize: face,
                        minWidth: 52,
                        fontSize: 11.5,
                        nameShown: shown,
                      ),
                    _AddTile(
                      onTap: addNumbered,
                      onLongPress: startAdding,
                      labelShown: shown,
                    ),
                    for (final name in _suggestions().take(8))
                      _SavedFace(
                        key: ValueKey('saved_$name'),
                        name: name,
                        onTap: () => _addSaved(name),
                        onLongPress: () => _editSaved(name),
                        labelShown: shown,
                      ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: FacesHintLine(controller: _c),
          ),
        ],
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({
    required this.onTap,
    required this.onLongPress,
    required this.labelShown,
  });

  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final double labelShown;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: context.l10n.addPersonButton,
      excludeSemantics: true,
      child: PressFade(
        onTap: onTap,
        onLongPress: onLongPress,
        child: SizedBox(
          width: 52,
          child: Column(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colors.primaryContainer,
                ),
                child: Icon(Icons.add, size: 20, color: colors.primary),
              ),
              const SizedBox(height: faceLabelGap),
              FoldAway(
                shown: labelShown,
                child: Text(
                  context.l10n.addPersonButton,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: colors.primary,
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

/// A name from an earlier bill, drawn as a dotted face after the +.
class _SavedFace extends StatelessWidget {
  const _SavedFace({
    super.key,
    required this.name,
    required this.onTap,
    required this.onLongPress,
    required this.labelShown,
  });

  final String name;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final double labelShown;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final letter = name.trim().characters.firstOrNull?.toUpperCase() ?? '?';
    return Semantics(
      button: true,
      label: context.l10n.addSavedName(name),
      excludeSemantics: true,
      child: PressFade(
        onTap: onTap,
        onLongPress: onLongPress,
        child: SizedBox(
          width: 52,
          child: Column(
            children: [
              CustomPaint(
                painter: _DashedCircle(colors.primary.withValues(alpha: 0.5)),
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Center(
                    child: Text(
                      letter,
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: colors.primary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: faceLabelGap),
              FoldAway(
                shown: labelShown,
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: colors.onSurfaceVariant,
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

class _DashedCircle extends CustomPainter {
  const _DashedCircle(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final rect = Offset.zero & size;
    const dashes = 16;
    const sweep = 2 * math.pi / dashes;
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(rect.deflate(1), i * sweep, sweep * 0.55, false, paint);
    }
  }

  @override
  bool shouldRepaint(_DashedCircle old) => old.color != color;
}

/// A name field with saved names below it, for adding someone (stays open
/// between names) or naming one person (closes when done).
class _NameSheet extends StatefulWidget {
  const _NameSheet({
    required this.title,
    required this.hint,
    required this.keepOpen,
    required this.suggestions,
    required this.onName,
    this.initial = '',
    this.error,
    this.onEdited,
    this.removeLabel,
    this.onRemove,
  });

  final String title;
  final String hint;
  final String initial;
  final bool keepOpen;
  final String? error;
  final List<String> suggestions;

  /// False keeps the sheet open, as when the name is taken.
  final bool Function(String name) onName;
  final VoidCallback? onEdited;
  final String? removeLabel;
  final VoidCallback? onRemove;

  @override
  State<_NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<_NameSheet> {
  late final _field = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _submit(String name) {
    if (name.trim().isEmpty) {
      // Return on an empty field means done.
      Navigator.of(context).pop();
      return;
    }
    if (!widget.onName(name)) return;
    if (!widget.keepOpen) {
      Navigator.of(context).pop();
      return;
    }
    // Clear after the keyboard has processed the Return key; the field
    // keeps focus, so the keyboard stays up for the next name.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _field.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.title,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _field,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: widget.hint,
                  filled: true,
                  fillColor: colors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  errorText: widget.error,
                ),
                textInputAction: TextInputAction.done,
                textCapitalization: TextCapitalization.words,
                // The iOS autocorrect buffer can re-send the previous name
                // right after the field is cleared; names don't need it.
                autocorrect: false,
                enableSuggestions: false,
                // onEditingComplete (not onSubmitted) keeps the keyboard up.
                onEditingComplete: () => _submit(_field.text),
                onChanged: (_) => widget.onEdited?.call(),
              ),
              if (widget.suggestions.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  l10n.savedNames,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final name in widget.suggestions.take(8))
                      _PillButton(
                        icon: Icons.add,
                        label: name,
                        onPressed: () => _submit(name),
                      ),
                  ],
                ),
              ],
              if (widget.onRemove != null) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onRemove!();
                  },
                  style: TextButton.styleFrom(foregroundColor: colors.error),
                  child: Text(widget.removeLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Everyone, with their share: rename by tapping, remove with the cross.
class _PeopleSheet extends StatelessWidget {
  const _PeopleSheet({
    required this.controller,
    required this.onRemove,
    required this.onRenamed,
  });

  final BillSplitController controller;
  final ValueChanged<Person> onRemove;
  final ValueChanged<String> onRenamed;

  Future<void> _rename(BuildContext context, Person person) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(
        initial: controller.isPlaceholder(person.id) ? '' : person.name,
        hint: person.name,
      ),
    );
    if (name != null && controller.renamePerson(person.id, name)) {
      onRenamed(name.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final people = controller.people;
    final initials = initialsFor(people);
    final currency = controller.parsedBill?.currency ?? 'USD';
    final colors = Theme.of(context).colorScheme;
    final l10n = context.l10n;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                l10n.peopleCount(people.length),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final person in people)
                    ListTile(
                      key: ValueKey('sheet_${person.id}'),
                      leading: PersonFace(
                        person: person,
                        initials: initials[person.id]!,
                        size: 40,
                      ),
                      title: Text(person.name),
                      subtitle: Text(
                        BillProcessor.formatCurrency(
                          controller.splitCalculations
                                  .where((s) => s.personId == person.id)
                                  .firstOrNull
                                  ?.totalOwed ??
                              0,
                          currency,
                        ),
                      ),
                      onTap: () => _rename(context, person),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: l10n.rename,
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _rename(context, person),
                          ),
                          IconButton(
                            tooltip: l10n.removePersonLabel(person.name),
                            icon: Icon(Icons.close, color: colors.error),
                            onPressed: () => onRemove(person),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Owns its text field's controller, so it lives as long as the dialog
/// does, through the closing animation.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initial, required this.hint});

  final String initial;
  final String hint;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _field = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.rename),
      content: TextField(
        controller: _field,
        autofocus: true,
        autocorrect: false,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(hintText: widget.hint),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_field.text),
          child: Text(l10n.done),
        ),
      ],
    );
  }
}

/// Starts wherever [lead] is, so a newly pinned card opens on the same
/// faces as the card it copies.
class _FollowingController extends ScrollController {
  _FollowingController(this.lead);

  final ScrollController lead;

  @override
  double get initialScrollOffset => lead.hasClients ? lead.offset : 0;
}

/// A small outlined pill with an icon, like a chip, whose label fades
/// while held.
class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 16),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.onSurface,
        iconColor: colors.primary,
        backgroundColor: colors.surface,
        side: BorderSide(color: colors.outline),
        shape: const StadiumBorder(),
        padding: const EdgeInsetsDirectional.fromSTEB(10, 6, 14, 6),
        minimumSize: const Size(0, 30),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: Theme.of(context).textTheme.labelLarge,
      ),
    );
  }
}
