import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../models/bill_models.dart';
import '../../theme/fruits.dart';

/// Two letters for each named person: the first of each name for "Maya
/// Ali" (MA), else the first two (Maya, Ma). When someone earlier has the
/// same pair, the first letter goes with the next free one (Mazen, Mz).
///
/// People [isUnnamed] says nobody named have none: they're a fruit. Once
/// there are more people than fruits, the second Blueberry is "#2".
Map<String, String> initialsFor(
  List<Person> people, {
  bool Function(String personId)? isUnnamed,
}) {
  final result = <String, String>{};
  final used = <String>{};
  final fruits = <String, int>{};
  for (final p in people) {
    if (isUnnamed?.call(p.id) ?? false) {
      final count = fruits.update(p.color, (n) => n + 1, ifAbsent: () => 1);
      result[p.id] = count == 1 ? '' : '#$count';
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

Color personColor(Person person) => Fruit.named(person.color).color;

/// A person's round face: their fruit, or their letters once named.
class PersonFace extends StatelessWidget {
  const PersonFace({
    super.key,
    required this.person,
    required this.initials,
    this.size = 46,
    this.ring,
  });

  final Person person;
  final String initials;
  final double size;

  /// A ring in this colour, to separate overlapping faces.
  final Color? ring;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: personColor(person),
      shape: BoxShape.circle,
      border: ring == null ? null : Border.all(color: ring!, width: 2),
    ),
    alignment: Alignment.center,
    child: FaceMark(
      person: person,
      initials: initials,
      size: size,
      color: Colors.white,
      on: personColor(person),
    ),
  );
}

/// What a circle [size] across holds, drawn in [color] over [on]: the
/// person's letters, or their fruit.
class FaceMark extends StatelessWidget {
  const FaceMark({
    super.key,
    required this.person,
    required this.initials,
    required this.size,
    required this.color,
    required this.on,
  });

  final Person person;
  final String initials;
  final double size;
  final Color color;
  final Color on;

  Widget _letters(String text, double scale) => Text(
    text,
    maxLines: 1,
    // They stay the circle's size whatever the text size.
    textScaler: TextScaler.noScaling,
    style: TextStyle(
      color: color,
      fontWeight: FontWeight.w800,
      fontSize: size * scale,
      height: 1.1,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final again = initials.startsWith('#');
    if (initials.isNotEmpty && !again) return _letters(initials, 0.36);
    final fruit = FruitIcon(
      Fruit.named(person.color),
      size: size * (again ? 0.42 : 0.6),
      color: color,
      detail: on,
    );
    if (!again) return fruit;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [fruit, _letters(initials.substring(1), 0.3)],
    );
  }
}

/// Up to [max] overlapping faces, then "+N".
class FaceStack extends StatelessWidget {
  const FaceStack({
    super.key,
    required this.people,
    required this.initials,
    this.max = 4,
    this.size = 32,
    this.ring = Colors.white,
  });

  final List<Person> people;
  final Map<String, String> initials;
  final int max;
  final double size;
  final Color ring;

  @override
  Widget build(BuildContext context) {
    if (people.isEmpty) return const SizedBox.shrink();
    final shown = people.take(max).toList();
    final more = people.length - shown.length;
    final step = size * 0.76;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size + (shown.length - 1) * step,
          height: size,
          child: Stack(
            children: [
              for (final (i, person) in shown.indexed)
                PositionedDirectional(
                  start: i * step,
                  child: PersonFace(
                    person: person,
                    initials: initials[person.id] ?? '',
                    size: size,
                    ring: ring,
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
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}
