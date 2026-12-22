import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../models/bill_models.dart';
import '../../theme/person_colors.dart';

/// Two letters for each named person: the first of each name for "Maya
/// Ali" (MA), else the first two (Maya, Ma). When someone earlier has the
/// same pair, the first letter goes with the next free one (Mazen, Mz).
///
/// People [isUnnamed] says nobody named are only a colour, so their label
/// is empty, until there are more people than colours; then it's their
/// number.
Map<String, String> initialsFor(
  List<Person> people, {
  bool Function(String personId)? isUnnamed,
}) {
  final result = <String, String>{};
  final used = <String>{};
  for (final p in people) {
    if (isUnnamed?.call(p.id) ?? false) {
      result[p.id] = people.length > PersonColors.colorNames.length
          ? RegExp(r'\d+').firstMatch(p.name)?.group(0) ?? ''
          : '';
      continue;
    }
    final words = [
      for (final word in p.name.trim().split(RegExp(r'\s+')))
        if (word.isNotEmpty) word.characters.toList(),
    ];
    if (words.isEmpty) {
      result[p.id] = '?';
      continue;
    }
    final first = words.first.first.toUpperCase();
    final options = [
      if (words.length > 1) '$first${words.last.first.toUpperCase()}',
      for (final c in words.first.skip(1)) '$first${c.toLowerCase()}',
      for (final word in words.skip(1))
        for (final c in word) '$first${c.toLowerCase()}',
    ];
    if (options.isEmpty) options.add(first);
    var number = 2;
    while (options.every(used.contains)) {
      options.add('$first${number++}');
    }
    final label = options.firstWhere((o) => !used.contains(o));
    used.add(label);
    result[p.id] = label;
  }
  return result;
}

/// The letters everyone's circle shows on the bill now.
Map<String, String> initialsOf(BillSplitController controller) =>
    initialsFor(controller.people, isUnnamed: controller.isPlaceholder);

Color personColor(Person person) =>
    PersonColors.getColorTheme(person.color)['ring']!;

/// A person's round face with their initials, if they have any.
class PersonFace extends StatelessWidget {
  const PersonFace({
    super.key,
    required this.person,
    required this.initials,
    this.size = 46,
    this.border = 0,
  });

  final Person person;
  final String initials;
  final double size;

  /// A white ring, to separate overlapping faces.
  final double border;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: personColor(person),
        shape: BoxShape.circle,
        border: border > 0
            ? Border.all(color: Colors.white, width: border)
            : null,
      ),
      alignment: Alignment.center,
      child: FaceLetters(initials, size: size, color: Colors.white),
    );
  }
}

/// The letters in a circle [size] across.
class FaceLetters extends StatelessWidget {
  const FaceLetters(
    this.letters, {
    super.key,
    required this.size,
    required this.color,
  });

  final String letters;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    letters,
    maxLines: 1,
    // The letters stay the circle's size whatever the text size.
    textScaler: TextScaler.noScaling,
    style: TextStyle(
      color: color,
      fontWeight: FontWeight.w800,
      fontSize: size * 0.36,
    ),
  );
}

/// Up to [max] overlapping faces, then "+N".
class FaceStack extends StatelessWidget {
  const FaceStack({
    super.key,
    required this.people,
    required this.initials,
    this.max = 3,
    this.size = 24,
  });

  final List<Person> people;
  final Map<String, String> initials;
  final int max;
  final double size;

  @override
  Widget build(BuildContext context) {
    final shown = people.take(max).toList();
    final more = people.length - shown.length;
    final overlap = size * 0.35;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size + (shown.length - 1) * (size - overlap),
          height: size,
          child: Stack(
            children: [
              for (var i = 0; i < shown.length; i++)
                PositionedDirectional(
                  start: i * (size - overlap),
                  child: PersonFace(
                    person: shown[i],
                    initials: initials[shown[i].id] ?? '',
                    size: size,
                    border: 2,
                  ),
                ),
            ],
          ),
        ),
        if (more > 0)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 4),
            child: Text(
              '+$more',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}
