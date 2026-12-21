import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Names from earlier bills, newest first, offered as one-tap suggestions.
/// They stay on the phone.
abstract class RecentNames {
  Future<List<String>> load();
  Future<void> remember(String name);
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
  Future<void> remember(String name) async {
    try {
      final names = await load();
      names
        ..removeWhere((n) => n.toLowerCase() == name.toLowerCase())
        ..insert(0, name);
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
}
