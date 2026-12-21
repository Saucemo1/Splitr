import 'package:material_ui/material_ui.dart';

import '../../models/bill_models.dart';
import '../../theme/person_colors.dart';

/// Short labels for faces: the first letter, or two when someone else
/// starts with the same one (Sam "Sa", Sara "Sr"; Person 2 "P2"), because
/// colours repeat after eight people.
Map<String, String> initialsFor(List<Person> people) {
  String first(Person p) =>
      p.name.trim().characters.firstOrNull?.toUpperCase() ?? '?';

  final result = <String, String>{};
  for (final p in people) {
    // A numbered person ("P1", "P12") shows the whole label.
    if (RegExp(r'^\p{L}\d{1,2}$', unicode: true).hasMatch(p.name.trim())) {
      result[p.id] = p.name.trim().toUpperCase();
      continue;
    }
    final letter = first(p);
    if (!people.any((o) => o.id != p.id && first(o) == letter)) {
      result[p.id] = letter;
      continue;
    }
    final digits = RegExp(r'\d+').firstMatch(p.name)?.group(0);
    final rest = p.name
        .trim()
        .characters
        .skip(1)
        .where((c) => c.trim().isNotEmpty);
    final options = [
      if (digits != null) '$letter$digits',
      for (final c in rest) '$letter${c.toLowerCase()}',
    ];
    // The first one nobody earlier in the list already has.
    result[p.id] = options.firstWhere(
      (label) => !result.values.contains(label),
      orElse: () => options.firstOrNull ?? letter,
    );
  }
  return result;
}

Color personColor(Person person) =>
    PersonColors.getColorTheme(person.color)['ring']!;

/// A person's round face with their initials.
/// How far the selection ring reaches outside a face.
const faceRingOutset = 6.0;

/// The gap between a face and the line under it: the ring plus a little
/// air, so a picked face's ring never touches its name.
const faceLabelGap = faceRingOutset + 3;

class PersonFace extends StatelessWidget {
  const PersonFace({
    super.key,
    required this.person,
    required this.initials,
    this.size = 46,
    this.selected = false,
    this.dimmed = false,
    this.border = 0,
  });

  final Person person;
  final String initials;
  final double size;
  final bool selected;
  final bool dimmed;

  /// A white ring, to separate overlapping faces.
  final double border;

  @override
  Widget build(BuildContext context) {
    final color = personColor(person);
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 150),
      opacity: dimmed ? 0.45 : 1,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: border > 0
              ? Border.all(color: Colors.white, width: border)
              : null,
          boxShadow: selected
              // Shadows paint in order: the coloured ring first, then a
              // white gap over its inner part.
              ? [
                  BoxShadow(color: color, spreadRadius: faceRingOutset),
                  const BoxShadow(color: Colors.white, spreadRadius: 3),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          initials,
          maxLines: 1,
          // The letters stay the circle's size whatever the text size.
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: size * (initials.characters.length > 1 ? 0.32 : 0.38),
          ),
        ),
      ),
    );
  }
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
