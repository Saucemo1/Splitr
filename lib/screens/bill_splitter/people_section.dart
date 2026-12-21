import '../../l10n/l10n.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../models/bill_models.dart';
import '../../services/bill_processor.dart';
import '../../services/recent_names.dart';
import 'face_tile.dart';
import 'person_face.dart';
import 'undo_snack_bar.dart';

/// "Who's splitting?": a sideways strip of faces that holds any size of
/// group. Tap faces to pick who you're assigning for, then tap items below.
/// New names go in a field that keeps the keyboard up between names, with
/// names from earlier bills one tap away. An even split can skip names and
/// just set how many people there are.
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
  final _nameController = TextEditingController();
  final _nameFocusNode = FocusNode();
  List<String> _recent = [];
  bool _adding = false;
  bool _settingHowMany = false;

  BillSplitController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _nameFocusNode.addListener(() {
      if (_nameFocusNode.hasFocus) {
        // Keep the field (and keyboard) up while names are being added,
        // even once the group is big enough to hide it otherwise.
        if (!_adding) setState(() => _adding = true);
      } else {
        _c.clearAddPersonError();
        if (_nameController.text.trim().isEmpty && _adding) {
          setState(() => _adding = false);
        }
      }
    });
    widget.recentNames.load().then((names) {
      if (mounted) setState(() => _recent = names);
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameFocusNode.dispose();
    super.dispose();
  }

  /// Opens the name field, as the + tile does.
  void startAdding() => _startAdding();

  void _startAdding() {
    HapticFeedback.selectionClick();
    setState(() => _adding = true);
    _nameFocusNode.requestFocus();
  }

  void _submitName() {
    final name = _nameController.text;
    if (name.trim().isEmpty) {
      // Return on an empty field means the user is done adding people.
      _nameFocusNode.unfocus();
      _c.clearAddPersonError();
      setState(() => _adding = false);
      return;
    }
    _add(name);
  }

  void _add(String name) {
    if (!_c.addPerson(name)) return;
    HapticFeedback.lightImpact();
    widget.recentNames.remember(name.trim());
    // Clear after the keyboard has processed the Return key. Keeping the
    // field focused keeps the keyboard up for the next name.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _nameController.clear();
    });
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

  void _showPeople({Person? focus}) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => ListenableBuilder(
        listenable: _c,
        builder: (sheetContext, _) => _PeopleSheet(
          controller: _c,
          focus: focus,
          onRemove: (person) {
            Navigator.of(sheetContext).pop();
            _removePerson(person);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final people = _c.people;
    final initials = initialsFor(people);
    final suggestions = [
      for (final name in _recent)
        if (!people.any((p) => p.name.toLowerCase() == name.toLowerCase()))
          name,
    ].take(6).toList();
    final showField = _adding || people.length < 2;
    final canSetHowMany = _c.isEvenSplit && !_adding;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.whosSplitting,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            if (people.length >= 2)
              ActionChip(
                label: Text(l10n.peopleCount(people.length)),
                avatar: const Icon(Icons.people_outline, size: 18),
                onPressed: _showPeople,
                shape: const StadiumBorder(),
                side: BorderSide(color: colors.outline),
                backgroundColor: colors.surface,
              ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          key: widget.stripKey,
          height: people.length >= 2 ? 100 : 84,
          child: ListView(
            scrollDirection: Axis.horizontal,
            // Room for the selection ring.
            padding: const EdgeInsets.symmetric(vertical: 6),
            clipBehavior: Clip.none,
            children: [
              for (final person in people)
                FaceTile(
                  key: ValueKey(person.id),
                  person: person,
                  initials: initials[person.id]!,
                  selected: _c.isSelected(person.id),
                  dimmed:
                      _c.selectedPeople.isNotEmpty && !_c.isSelected(person.id),
                  share: shareTextOf(_c, person.id),
                  onTap: () => _c.toggleSelected(person.id),
                  onLongPress: () => _showPeople(focus: person),
                ),
              _AddTile(onTap: _startAdding),
            ],
          ),
        ),
        FacesHintLine(controller: _c),
        if (showField) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _nameController,
            focusNode: _nameFocusNode,
            decoration: InputDecoration(
              hintText: l10n.personNameHint,
              prefixIcon: const Icon(Icons.person_add_alt),
              filled: true,
              fillColor: colors.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: colors.outline),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: colors.outline),
              ),
              errorText: _c.addPersonError == null ? null : l10n.duplicateName,
            ),
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.words,
            // The iOS autocorrect buffer can re-send the previous name right
            // after the field is cleared; names don't need it anyway.
            autocorrect: false,
            enableSuggestions: false,
            // onEditingComplete (not onSubmitted) keeps the keyboard up
            // between names.
            onEditingComplete: _submitName,
            onChanged: (_) => _c.clearAddPersonError(),
          ),
          if (suggestions.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final name in suggestions)
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 16),
                    label: Text(name),
                    shape: const StadiumBorder(),
                    side: BorderSide(color: colors.outline),
                    backgroundColor: colors.surface,
                    onPressed: () {
                      // Stay open so several names can be tapped in a row.
                      setState(() => _adding = true);
                      _add(name);
                    },
                  ),
              ],
            ),
          ],
        ],
        if (canSetHowMany) ...[
          const SizedBox(height: 4),
          _settingHowMany
              ? _HowMany(controller: _c)
              : TextButton.icon(
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    setState(() => _settingHowMany = true);
                  },
                  icon: const Icon(Icons.tag, size: 18),
                  label: Text(l10n.setHowMany),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    alignment: AlignmentDirectional.centerStart,
                  ),
                ),
        ],
      ],
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: context.l10n.addPersonButton,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 64,
          child: Column(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colors.primaryContainer,
                ),
                child: Icon(Icons.add, color: colors.primary),
              ),
              const SizedBox(height: 6),
              Text(
                context.l10n.addPersonButton,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// For an even split: just the number of people, no names.
class _HowMany extends StatelessWidget {
  const _HowMany({required this.controller});

  final BillSplitController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final count = controller.people.length;
    final named = controller.people
        .where((p) => !controller.isPlaceholder(p.id))
        .length;

    void set(int n) {
      HapticFeedback.selectionClick();
      controller.setHeadcount(n, l10n.personNumber);
    }

    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outline),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n.howMany,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            onPressed: count > named && count > 1 ? () => set(count - 1) : null,
            icon: const Icon(Icons.remove_circle_outline),
            tooltip: '−',
          ),
          SizedBox(
            width: 32,
            child: Text(
              '$count',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          IconButton(
            onPressed: count < 50 ? () => set(count + 1) : null,
            icon: const Icon(Icons.add_circle_outline),
            tooltip: '+',
          ),
        ],
      ),
    );
  }
}

/// Everyone, with their share: rename by tapping, remove with the cross.
class _PeopleSheet extends StatelessWidget {
  const _PeopleSheet({
    required this.controller,
    required this.onRemove,
    this.focus,
  });

  final BillSplitController controller;
  final ValueChanged<Person> onRemove;
  final Person? focus;

  Future<void> _rename(BuildContext context, Person person) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(
        initial: controller.isPlaceholder(person.id) ? '' : person.name,
        hint: person.name,
      ),
    );
    if (name != null) controller.renamePerson(person.id, name);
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
                      selected: person.id == focus?.id,
                      selectedTileColor: colors.primaryContainer.withValues(
                        alpha: 0.4,
                      ),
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
