// Split screen: pick PDF, choose parts or custom ranges, split, show results.
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'native.dart';
import 'reader_screen.dart';
import 'recents.dart';
import 'strings.dart';

class SplitScreen extends StatefulWidget {
  const SplitScreen({super.key});
  @override
  State<SplitScreen> createState() => _SplitScreenState();
}

class _SplitScreenState extends State<SplitScreen> {
  PdfFile? file;
  int totalPages = 0;
  final partsCtl = TextEditingController(text: '2');
  final rangesCtl = TextEditingController();
  bool advanced = false;
  String? folderUri; // null = default Documents/PDF Splitter
  bool busy = false;
  int done = 0, total = 1;
  SplitResult? result;
  String? error;

  @override
  void initState() {
    super.initState();
    Native.onProgress = (d, t) {
      if (mounted) setState(() { done = d; total = t; });
    };
  }

  @override
  void dispose() {
    Native.onProgress = null;
    super.dispose();
  }

  Future<void> _pick() async {
    final f = await Native.pickPdf();
    if (f == null) return;
    setState(() { file = f; totalPages = 0; result = null; error = null; });
    try {
      // Only reads the page list, not the whole file.
      int n;
      try {
        PdfDocument doc;
        try {
          doc = await PdfDocument.openFile(f.path,
              passwordProvider: () => _askPassword());
        } catch (_) {
          doc = await PdfDocument.openFile(await Native.copyToCache(f.uri),
              passwordProvider: () => _askPassword());
        }
        n = doc.pages.length;
        doc.dispose();
      } catch (_) {
        // Viewer engine failed: count pages with the splitter engine instead.
        // If the splitter can read it, splitting still works.
        n = await Native.pageCount(f.path, f.uri);
      }
      setState(() => totalPages = n);
    } catch (e) {
      setState(() => error = '${tr('corrupt')}\n$e');
    }
  }

  Future<String?> _askPassword() async {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text(tr('password')),
        content: TextField(
            controller: c, obscureText: true,
            decoration: InputDecoration(hintText: tr('enterPassword'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, c.text), child: Text(tr('ok'))),
        ],
      ),
    );
  }

  /// Equal split. Extra pages go to the last part.
  List<List<int>> _equalRanges(int pages, int parts) {
    final base = pages ~/ parts;
    final out = <List<int>>[];
    var start = 1;
    for (var i = 0; i < parts; i++) {
      final end = (i == parts - 1) ? pages : start + base - 1;
      out.add([start, end]);
      start = end + 1;
    }
    return out;
  }

  /// Reads text like "1-100, 101-350, 351-end". Returns null if not valid.
  List<List<int>>? _parseRanges(String s, int pages) {
    final out = <List<int>>[];
    for (final part in s.split(',')) {
      final t = part.trim().toLowerCase();
      if (t.isEmpty) continue;
      int a, b;
      final m = RegExp(r'^(\d+)\s*-\s*(\d+|end)$').firstMatch(t);
      if (m != null) {
        a = int.parse(m[1]!);
        b = m[2] == 'end' ? pages : int.parse(m[2]!);
      } else if (RegExp(r'^\d+$').hasMatch(t)) {
        a = b = int.parse(t);
      } else {
        return null;
      }
      if (a < 1 || b > pages || a > b) return null;
      out.add([a, b]);
    }
    return out.isEmpty ? null : out;
  }

  /// Ranges the user currently asked for (null = input not valid yet).
  List<List<int>>? get _ranges {
    if (totalPages == 0) return null;
    if (advanced) return _parseRanges(rangesCtl.text, totalPages);
    final n = int.tryParse(partsCtl.text.trim());
    if (n == null || n < 2 || n > totalPages) return null;
    return _equalRanges(totalPages, n);
  }

  Future<void> _split() async {
    final r = _ranges;
    if (r == null) {
      setState(() => error = advanced ? tr('badRanges') : tr('badNumber'));
      return;
    }
    final base = file!.name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
    setState(() { busy = true; error = null; result = null; done = 0; total = r.length; });
    try {
      final res = await Native.split(
          path: file!.path, uri: file!.uri, baseName: base, ranges: r, folderUri: folderUri);
      setState(() => result = res);
    } catch (e) {
      setState(() => error = '${tr('error')}: $e');
    } finally {
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _ranges;
    return Scaffold(
      appBar: AppBar(title: Text(tr('split'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SizedBox(
            height: 64,
            child: FilledButton.icon(
              onPressed: busy ? null : _pick,
              icon: const Icon(Icons.folder_open, size: 30),
              label: Text(tr('pick'), style: const TextStyle(fontSize: 18)),
            ),
          ),
          if (file != null) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${tr('name')}: ${file!.name}'),
                  Text('${tr('size')}: ${formatSize(file!.size)}'),
                  Text('${tr('pages')}: ${totalPages == 0 ? '...' : totalPages}'),
                ]),
              ),
            ),
          ],
          if (totalPages > 0) ...[
            const SizedBox(height: 12),
            SwitchListTile(
              title: Text(tr('advanced')),
              value: advanced,
              onChanged: (v) => setState(() => advanced = v),
            ),
            if (!advanced)
              TextField(
                controller: partsCtl,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                    labelText: tr('parts'),
                    helperText: '${tr('partsHint')} ($totalPages)',
                    border: const OutlineInputBorder()),
              )
            else
              TextField(
                controller: rangesCtl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                    labelText: tr('advanced'),
                    helperText: tr('rangesHint'),
                    border: const OutlineInputBorder()),
              ),
            const SizedBox(height: 12),
            if (r != null) ...[
              Text(tr('preview'), style: Theme.of(context).textTheme.titleMedium),
              // Preview is capped at 50 lines so a huge number of parts stays fast.
              for (var i = 0; i < r.length && i < 50; i++)
                Text('Part ${i + 1}: ${r[i][0]}-${r[i][1]}  (${r[i][1] - r[i][0] + 1} ${tr('pagesWord')})'),
              if (r.length > 50) Text('... +${r.length - 50}'),
            ],
            const SizedBox(height: 12),
            Text('${tr('folder')}: ${folderUri == null ? tr('defaultFolder') : Uri.decodeFull(folderUri!)}'),
            Row(children: [
              TextButton(
                onPressed: busy ? null : () async {
                  final f = await Native.pickFolder();
                  if (f != null) setState(() => folderUri = f);
                },
                child: Text(tr('chooseFolder')),
              ),
              if (folderUri != null)
                TextButton(
                    onPressed: () => setState(() => folderUri = null),
                    child: const Text('Reset')),
            ]),
            const SizedBox(height: 8),
            SizedBox(
              height: 64,
              child: FilledButton(
                onPressed: (busy || r == null) ? null : _split,
                child: Text(busy ? tr('working') : tr('startSplit'),
                    style: const TextStyle(fontSize: 20)),
              ),
            ),
          ],
          if (busy) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(value: total == 0 ? null : done / total),
            Text('$done / $total'),
          ],
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(error!, style: const TextStyle(color: Colors.red)),
            ),
          if (result != null) ...[
            const SizedBox(height: 16),
            Text('${tr('timeTaken')}: ${(result!.millis / 1000).toStringAsFixed(2)} s',
                style: Theme.of(context).textTheme.titleMedium),
            for (final p in result!.parts)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text(formatSize(p.size)),
                    Wrap(spacing: 8, children: [
                      OutlinedButton(onPressed: () => Native.share(p.uri), child: Text(tr('share'))),
                      OutlinedButton(
                        onPressed: () async {
                          final f = await Native.openUri(p.uri);
                          if (f != null && mounted) {
                            await Recents.add(f.uri, f.name, f.size);
                            if (!mounted) return;
                            Navigator.push(context,
                                MaterialPageRoute(builder: (_) => ReaderScreen(file: f)));
                          }
                        },
                        child: Text(tr('open')),
                      ),
                      OutlinedButton(
                          onPressed: () => Native.openFolder(folderUri),
                          child: Text(tr('openFolder'))),
                    ]),
                  ]),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
