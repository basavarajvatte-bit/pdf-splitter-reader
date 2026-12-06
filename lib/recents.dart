// Remembers recent files and the last page read in each file.
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class RecentItem {
  final String uri, name;
  final int size, time;
  RecentItem(this.uri, this.name, this.size, this.time);
  Map<String, dynamic> toJson() =>
      {'uri': uri, 'name': name, 'size': size, 'time': time};
  factory RecentItem.fromJson(Map m) =>
      RecentItem(m['uri'], m['name'], m['size'], m['time']);
}

class Recents {
  static const _key = 'recents';

  static Future<List<RecentItem>> list() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null) return [];
    return (jsonDecode(raw) as List).map((e) => RecentItem.fromJson(e)).toList();
  }

  static Future<void> add(String uri, String name, int size) async {
    final p = await SharedPreferences.getInstance();
    final items = await list();
    items.removeWhere((e) => e.uri == uri);
    items.insert(0, RecentItem(uri, name, size, DateTime.now().millisecondsSinceEpoch));
    if (items.length > 30) items.removeRange(30, items.length); // keep last 30
    await p.setString(_key, jsonEncode(items.map((e) => e.toJson()).toList()));
  }

  static Future<int> lastPage(String uri) async =>
      (await SharedPreferences.getInstance()).getInt('page_$uri') ?? 1;

  static Future<void> saveLastPage(String uri, int page) async =>
      (await SharedPreferences.getInstance()).setInt('page_$uri', page);
}

String formatSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}
