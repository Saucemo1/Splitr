import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Names from earlier bills, newest first, offered as one-tap suggestions.
/// They stay on the phone.
abstract class RecentNames {
  Future<List<String>> load();
  Future<void> remember(String name);

  /// Stops suggesting [name].
  Future<void> forget(String name);

  /// Puts [to] in place of [from], keeping its place in the list.
  Future<void> rename(String from, String to);
}

/// The list after [rename]: [to] where [from] was, once.
List<String> renamedIn(List<String> names, String from, String to) {
  final out = <String>[];
  for (final n in names) {
    final name = n.toLowerCase() == from.toLowerCase() ? to : n;
    if (!out.any((o) => o.toLowerCase() == name.toLowerCase())) out.add(name);
  }
  return out;
}

/// Keeps the last [limit] names in a small file in the app's own folder.
/// Any failure to read or write just means no suggestions.
class FileRecentNames implements RecentNames {
  FileRecentNames({this.limit = 12});

  final int limit;

  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/recent_names.json');
  }

  @override
  Future<List<String>> load() async {
    try {
      final file = await _file();
      if (!file.existsSync()) return [];
      final data = jsonDecode(await file.readAsString());
      return [for (final name in data as List) name as String];
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> remember(String name) => _update(
    (names) => names
      ..removeWhere((n) => n.toLowerCase() == name.toLowerCase())
      ..insert(0, name),
  );

  @override
  Future<void> forget(String name) => _update(
    (names) => names..removeWhere((n) => n.toLowerCase() == name.toLowerCase()),
  );

  @override
  Future<void> rename(String from, String to) =>
      _update((names) => renamedIn(names, from, to));

  Future<void> _update(List<String> Function(List<String>) change) async {
    try {
      final names = change(await load());
      final file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(names.take(limit).toList()));
    } catch (_) {
      // Suggestions are a convenience; never fail the split over them.
    }
  }
}

/// For tests, and anywhere names shouldn't be kept.
class MemoryRecentNames implements RecentNames {
  MemoryRecentNames([List<String> names = const []]) : _names = [...names];

  final List<String> _names;

  @override
  Future<List<String>> load() async => List.of(_names);

  @override
  Future<void> remember(String name) async {
    _names
      ..removeWhere((n) => n.toLowerCase() == name.toLowerCase())
      ..insert(0, name);
  }

  @override
  Future<void> forget(String name) async =>
      _names.removeWhere((n) => n.toLowerCase() == name.toLowerCase());

  @override
  Future<void> rename(String from, String to) async {
    final renamed = renamedIn(_names, from, to);
    _names
      ..clear()
      ..addAll(renamed);
  }
}
