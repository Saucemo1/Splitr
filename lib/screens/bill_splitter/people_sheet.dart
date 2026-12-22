import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../l10n/l10n.dart';
import '../../models/bill_models.dart';
import '../../services/recent_names.dart';
import '../../services/split_share_text.dart';
import '../../theme/fruits.dart';
import '../../ui/slip_dialog.dart';
import 'person_face.dart';
import 'undo_snack_bar.dart';

/// Opens "Who's here?": everyone so far with what they had, to name or
/// remove, and a field to add someone.
Future<void> showPeopleSheet(
  BuildContext context,
  BillSplitController controller,
  RecentNames recentNames,
) {
  HapticFeedback.selectionClick();
  controller.clearAddPersonError();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PeopleSheet(
      controller: controller,
      recentNames: recentNames,
      onRemove: (person) => _removeWithUndo(context, controller, person),
    ),
  );
}

void _removeWithUndo(
  BuildContext context,
  BillSplitController controller,
  Person person,
) {
  final snapshot = controller.snapshot();
  controller.removePerson(person.id);
  HapticFeedback.mediumImpact();
  showUndoSnackBar(
    context,
    message: context.l10n.removedPerson(person.name),
    controller: controller,
    snapshot: snapshot,
  );
}

class _PeopleSheet extends StatefulWidget {
  const _PeopleSheet({
    required this.controller,
    required this.recentNames,
    required this.onRemove,
  });

  final BillSplitController controller;
  final RecentNames recentNames;
  final ValueChanged<Person> onRemove;

  @override
  State<_PeopleSheet> createState() => _PeopleSheetState();
}

class _PeopleSheetState extends State<_PeopleSheet> {
  final _names = <String, TextEditingController>{};
  final _newName = TextEditingController();
  final _newFocus = FocusNode();
  List<String> _recent = [];

  /// The person whose typed name someone else already has, or [_someoneNew].
  String? _taken;
  static const _someoneNew = '';

  BillSplitController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    widget.recentNames.load().then((names) {
      if (mounted) setState(() => _recent = names);
    });
  }

  @override
  void dispose() {
    for (final field in _names.values) {
      field.dispose();
    }
    _newName.dispose();
    _newFocus.dispose();
    super.dispose();
  }

  TextEditingController _fieldOf(Person person) => _names.putIfAbsent(
    person.id,
    () => TextEditingController(
      text: _c.isPlaceholder(person.id) ? '' : person.name,
    ),
  );

  void _remember(String name) {
    widget.recentNames.remember(name);
    _recent = [
      name,
      ..._recent.where((n) => n.toLowerCase() != name.toLowerCase()),
    ];
  }

  /// Saves what was typed for [person]; an empty name takes theirs away.
  void _saveName(Person person) {
    final field = _names[person.id];
    final current = _c.personById(person.id);
    if (field == null || current == null) return;
    final name = field.text.trim();
    var taken = false;
    if (name.isEmpty) {
      _c.unnamePerson(person.id, fruitNames(context.l10n));
    } else if (_c.isPlaceholder(person.id) || name != current.name) {
      taken = !_c.renamePerson(person.id, name);
      if (!taken) _remember(name);
    }
    if (mounted) {
      setState(() {
        if (taken) {
          _taken = person.id;
        } else if (_taken == person.id) {
          _taken = null;
        }
      });
    }
  }

  void _saveAll() {
    for (final person in _c.people) {
      _saveName(person);
    }
  }

  /// Adds someone by [name], or unnamed when it's empty.
  bool _add(String name) {
    final added = name.trim().isEmpty
        ? _c.addNumbered(fruitNames(context.l10n))
        : _c.addPerson(name);
    if (added) HapticFeedback.lightImpact();
    setState(() {
      _taken = added ? null : _someoneNew;
      if (added && name.trim().isNotEmpty) _remember(name.trim());
    });
    return added;
  }

  void _addTyped() {
    if (!_add(_newName.text)) return;
    // Clear after the keyboard has processed the Return key; the field
    // keeps focus, so the keyboard stays up for the next name.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _newName.clear();
    });
  }

  /// Return on an empty field means done.
  void _submitNew() {
    if (_newName.text.trim().isEmpty) {
      Navigator.of(context).pop();
    } else {
      _addTyped();
    }
  }

  void _remove(Person person) {
    Navigator.of(context).pop();
    widget.onRemove(person);
  }

  /// Holding a saved name: edit it, or stop suggesting it.
  Future<void> _editSaved(String name) async {
    HapticFeedback.selectionClick();
    final to = await showSlip<String>(
      context,
      builder: (_) => _SavedNameDialog(name: name),
    );
    if (to == null || !mounted) return;
    if (to.isEmpty) {
      widget.recentNames.forget(name);
      setState(
        () => _recent = [
          for (final n in _recent)
            if (n.toLowerCase() != name.toLowerCase()) n,
        ],
      );
    } else if (to != name) {
      widget.recentNames.rename(name, to);
      setState(() => _recent = renamedIn(_recent, name, to));
    }
  }

  /// Everyone with their names as typed so far, so the letters in a circle
  /// follow the typing.
  Map<String, String> _lettersAsTyped(List<Person> people) => initialsFor(
    [for (final p in people) p.copyWith(name: _typed(p) ?? p.name)],
    isUnnamed: (id) => _names[id]?.text.trim().isEmpty ?? _c.isPlaceholder(id),
  );

  String? _typed(Person p) {
    final text = _names[p.id]?.text.trim() ?? '';
    return text.isEmpty ? null : text;
  }

  @override
  Widget build(BuildContext context) => PopScope(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) _saveAll();
    },
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: ListenableBuilder(
            listenable: _c,
            builder: (context, _) => _buildList(context),
          ),
        ),
      ),
    ),
  );

  Widget _buildList(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final people = _c.people;
    for (final person in people) {
      _fieldOf(person);
    }
    final letters = _lettersAsTyped(people);
    final suggestions = [
      for (final name in _recent)
        if (!people.any(
          (p) =>
              p.name.toLowerCase() ==
              BillSplitController.fitName(name).toLowerCase(),
        ))
          name,
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.whosHere,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        for (final person in people)
          Padding(
            key: ValueKey('person_${person.id}'),
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                PersonFace(
                  person: person,
                  initials: letters[person.id] ?? '',
                  size: 40,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Focus(
                        canRequestFocus: false,
                        skipTraversal: true,
                        onFocusChange: (focused) {
                          if (!focused) _saveName(person);
                        },
                        child: _NameField(
                          controller: _fieldOf(person),
                          hint: _c.isPlaceholder(person.id)
                              ? '${person.name} · ${l10n.addName}'
                              : l10n.addName,
                          label: person.name,
                          error: _taken == person.id
                              ? l10n.duplicateName
                              : null,
                          onChanged: () => setState(() {
                            if (_taken == person.id) _taken = null;
                          }),
                          onDone: () => FocusScope.of(context).unfocus(),
                        ),
                      ),
                      _Had(controller: _c, person: person),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: l10n.removePersonLabel(person.name),
                  icon: const Icon(Icons.close, size: 20),
                  color: colors.onSurfaceVariant,
                  onPressed: () => _remove(person),
                ),
              ],
            ),
          ),
        if (_c.isFull)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              l10n.groupFull(BillSplitController.maxPeople),
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: colors.primaryContainer,
                    child: Icon(Icons.add, color: colors.primary),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _NameField(
                    key: const ValueKey('new-person'),
                    controller: _newName,
                    focusNode: _newFocus,
                    hint: l10n.someoneNew,
                    error: _taken == _someoneNew ? l10n.duplicateName : null,
                    onChanged: () {
                      if (_taken == _someoneNew) setState(() => _taken = null);
                    },
                    onDone: _submitNew,
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _addTyped,
                  child: Text(l10n.addPersonButton),
                ),
              ],
            ),
          ),
        if (!_c.isFull && suggestions.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final name in suggestions.take(8))
                Semantics(
                  label: l10n.addSavedName(name),
                  button: true,
                  excludeSemantics: true,
                  onTap: () => _add(name),
                  onLongPress: () => _editSaved(name),
                  child: OutlinedButton(
                    onPressed: () => _add(name),
                    onLongPress: () => _editSaved(name),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.primary,
                      side: BorderSide(color: colors.outline),
                      shape: const StadiumBorder(),
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    child: Text(name),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// What someone had so far, or that they only share.
class _Had extends StatelessWidget {
  const _Had({required this.controller, required this.person});

  final BillSplitController controller;
  final Person person;

  @override
  Widget build(BuildContext context) {
    final items = [
      for (final item in controller.effectiveItems)
        if (controller.claimersOf(item.id).any((p) => p.id == person.id))
          itemHadLabel(
            item.copyWith(
              assignedQuantity: controller.unitsFor(item.id, person.id),
            ),
          ),
    ];
    return Text(
      items.isEmpty
          ? context.l10n.sharedItemsOnly
          : items.join(context.l10n.listSeparator),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 12,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _NameField extends StatelessWidget {
  const _NameField({
    super.key,
    required this.controller,
    required this.hint,
    this.label,
    required this.onChanged,
    required this.onDone,
    this.focusNode,
    this.error,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hint;

  /// Whose name it is, for VoiceOver to say before the hint.
  final String? label;
  final String? error;
  final VoidCallback onChanged;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    UnderlineInputBorder line(Color color) =>
        UnderlineInputBorder(borderSide: BorderSide(color: color));
    return Semantics(
      label: label,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          isDense: true,
          filled: false,
          contentPadding: const EdgeInsets.symmetric(vertical: 6),
          hintText: hint,
          hintStyle: TextStyle(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w400,
          ),
          errorText: error,
          errorMaxLines: 2,
          border: line(colors.outline),
          enabledBorder: line(colors.outline),
          focusedBorder: line(colors.primary),
        ),
        inputFormatters: [
          LengthLimitingTextInputFormatter(BillSplitController.maxNameLength),
        ],
        textInputAction: TextInputAction.done,
        textCapitalization: TextCapitalization.words,
        // The iOS autocorrect buffer can re-send the previous name right
        // after the field is cleared; names don't need it.
        autocorrect: false,
        enableSuggestions: false,
        // onEditingComplete (not onSubmitted) keeps the keyboard up.
        onEditingComplete: onDone,
        onChanged: (_) => onChanged(),
      ),
    );
  }
}

/// Edits a saved name. Closes with the new name, or '' to forget it.
class _SavedNameDialog extends StatefulWidget {
  const _SavedNameDialog({required this.name});

  final String name;

  @override
  State<_SavedNameDialog> createState() => _SavedNameDialogState();
}

class _SavedNameDialogState extends State<_SavedNameDialog> {
  late final _field = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  /// An emptied field changes nothing: forgetting has its own button.
  void _done() {
    final name = _field.text.trim();
    Navigator.of(context).pop(name.isEmpty ? null : name);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final line = UnderlineInputBorder(
      borderSide: BorderSide(
        color: Theme.of(context).colorScheme.primary,
        width: 2,
      ),
    );
    return SlipDialog(
      title: l10n.editSavedName,
      action: l10n.done,
      onAction: _done,
      other: l10n.forgetSavedName,
      onOther: () => Navigator.of(context).pop(''),
      otherRemoves: true,
      child: TextField(
        controller: _field,
        inputFormatters: [
          LengthLimitingTextInputFormatter(BillSplitController.maxNameLength),
        ],
        autofocus: true,
        autocorrect: false,
        textCapitalization: TextCapitalization.words,
        style: const TextStyle(fontSize: 18),
        decoration: InputDecoration(
          filled: false,
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          enabledBorder: line,
          focusedBorder: line,
        ),
        onSubmitted: (_) => _done(),
      ),
    );
  }
}
