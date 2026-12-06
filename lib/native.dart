// Talks to the Android (Kotlin) code. The Kotlin code does the heavy work:
// picking files, splitting PDFs, saving, sharing.
import 'package:flutter/services.dart';

class PdfFile {
  final String uri; // permanent address of the file (saved in recents)
  final String path; // temporary path that the viewer can open
  final String name;
  final int size;
  PdfFile(this.uri, this.path, this.name, this.size);

  factory PdfFile.fromMap(Map m) => PdfFile(
      m['uri'] as String, m['path'] as String, m['name'] as String,
      (m['size'] as num).toInt());
}

class SplitPart {
  final String name;
  final String uri;
  final int size;
  SplitPart(this.name, this.uri, this.size);
}

class SplitResult {
  final List<SplitPart> parts;
  final int millis;
  SplitResult(this.parts, this.millis);
}

class Native {
  static const _c = MethodChannel('pdfsplit');

  /// Called while splitting: (finishedParts, totalParts)
  static void Function(int done, int total)? onProgress;

  static void init() {
    _c.setMethodCallHandler((call) async {
      if (call.method == 'progress') {
        final a = call.arguments as Map;
        onProgress?.call(a['done'] as int, a['total'] as int);
      }
    });
  }

  /// Opens the system file picker (no storage permission needed).
  static Future<PdfFile?> pickPdf() async {
    final m = await _c.invokeMapMethod<String, dynamic>('pickPdf');
    return m == null ? null : PdfFile.fromMap(m);
  }

  /// Re-opens a file we saw before (used by "Recent files").
  static Future<PdfFile?> openUri(String uri) async {
    final m = await _c.invokeMapMethod<String, dynamic>('openUri', {'uri': uri});
    return m == null ? null : PdfFile.fromMap(m);
  }

  /// Backup plan: copy the file into app cache if the viewer cannot open it directly.
  static Future<String> copyToCache(String uri) async =>
      (await _c.invokeMethod<String>('copyToCache', {'uri': uri}))!;

  /// Returns folder uri, or null if cancelled.
  static Future<String?> pickFolder() => _c.invokeMethod<String>('pickFolder');

  /// Page count using the PDFBox engine (backup when the viewer cannot open the file).
  static Future<int> pageCount(String path, String uri) async =>
      (await _c.invokeMethod<int>('pageCount', {'path': path, 'uri': uri}))!;

  static Future<SplitResult> split({
    required String path,
    String? uri,
    required String baseName,
    required List<List<int>> ranges,
    String? folderUri,
  }) async {
    final m = await _c.invokeMapMethod<String, dynamic>('split', {
      'path': path,
      'uri': uri,
      'base': baseName,
      'ranges': ranges,
      'folder': folderUri,
    });
    final list = (m!['parts'] as List)
        .map((e) => SplitPart(e['name'], e['uri'], (e['size'] as num).toInt()))
        .toList();
    return SplitResult(list, (m['millis'] as num).toInt());
  }

  static Future<void> share(String uri) => _c.invokeMethod('share', {'uri': uri});
  static Future<void> openFolder(String? folderUri) =>
      _c.invokeMethod('openFolder', {'folder': folderUri});
}
