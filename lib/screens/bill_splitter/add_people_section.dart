import '../../l10n/l10n.dart';

import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../models/bill_models.dart';
import '../../theme/person_colors.dart';
import '../../ui/chips/app_chip.dart';
import 'section_header.dart';
import 'undo_snack_bar.dart';

/// Step 2: type names to add people; tap a name to remove that person.
class AddPeopleSection extends StatefulWidget {
  const AddPeopleSection({super.key, required this.controller});

  final BillSplitController controller;

  @override
  State<AddPeopleSection> createState() => _AddPeopleSectionState();
}

class _AddPeopleSectionState extends State<AddPeopleSection> {
  final _nameController = TextEditingController();
  final _nameFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    // Clear the name error when the user leaves the field.
    _nameFocusNode.addListener(() {
      if (!_nameFocusNode.hasFocus) widget.controller.clearAddPersonError();
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameFocusNode.dispose();
    super.dispose();
  }

  void _addPerson() {
    final name = _nameController.text;
    if (name.trim().isEmpty) {
      // "Done" on an empty field means the user is finished adding people.
      _nameFocusNode.unfocus();
      widget.controller.clearAddPersonError();
      return;
    }
    if (widget.controller.addPerson(name)) {
      // Clear after the keyboard has processed the Return key.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _nameController.clear();
      });
    }
  }

  /// Removes at once and offers Undo, which also brings back everything
  /// that person had been assigned.
  void _removePerson(Person person) {
    final controller = widget.controller;
    final snapshot = controller.snapshot();
    controller.removePerson(person.id);
    showUndoSnackBar(
      context,
      message: context.l10n.removedPerson(person.name),
      controller: controller,
      snapshot: snapshot,
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final people = controller.people;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 40),
        SectionHeader(step: 2, title: context.l10n.addPeopleStep),
        const SizedBox(height: 24),
        TextField(
          controller: _nameController,
          focusNode: _nameFocusNode,
          decoration: InputDecoration(
            hintText: context.l10n.personNameHint,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            errorText: controller.addPersonError == null
                ? null
                : context.l10n.duplicateName,
          ),
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.words,
          // The iOS keyboard's autocorrect buffer can re-send the previous
          // name right after the field is cleared; names don't need it anyway.
          autocorrect: false,
          enableSuggestions: false,
          // onEditingComplete (not onSubmitted) keeps the keyboard attached
          // between names. Unfocusing and refocusing after each name left the
          // keyboard out of sync with the cleared field, so the next name was
          // merged with the previous one or lost.
          onEditingComplete: _addPerson,
          onChanged: (_) => controller.clearAddPersonError(),
        ),
        if (people.isNotEmpty) ...[
          const SizedBox(height: 20),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final person in people)
                AppChip(
                  label: person.name,
                  isSelected: false,
                  backgroundColor: PersonColors.getColorTheme(
                    person.color,
                  )['unselected'],
                  selectedBackgroundColor: PersonColors.getColorTheme(
                    person.color,
                  )['selected'],
                  ringColor: PersonColors.getColorTheme(person.color)['ring'],
                  responsive: true,
                  leading: Icon(
                    Icons.close,
                    size: 16,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  semanticsLabel: context.l10n.removePersonLabel(person.name),
                  onTap: () => _removePerson(person),
                  onSelectionChanged: () {}, // No haptic for remove action
                ),
            ],
          ),
        ],
      ],
    );
  }
}
