// Home screen: two big buttons + recent files list.
import 'package:flutter/material.dart';
import 'native.dart';
import 'reader_screen.dart';
import 'recents.dart';
import 'settings.dart';
import 'split_screen.dart';
import 'strings.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<RecentItem> recents = [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final r = await Recents.list();
    if (mounted) setState(() => recents = r);
  }

  Future<void> _openReader(PdfFile f) async {
    await Recents.add(f.uri, f.name, f.size);
    if (!mounted) return;
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => ReaderScreen(file: f)));
    _reload();
  }

  Future<void> _pickAndRead() async {
    final f = await Native.pickPdf();
    if (f != null) await _openReader(f);
  }

  Future<void> _openRecent(RecentItem r) async {
    try {
      final f = await Native.openUri(r.uri);
      if (f != null) await _openReader(f);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('${tr('error')}: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('app')),
        actions: [
          TextButton(
            onPressed: () =>
                settings.setLang(settings.lang == 'en' ? 'hi' : 'en'),
            child: Text(settings.lang == 'en' ? 'हिन्दी' : 'English'),
          ),
          IconButton(
            icon: Icon(settings.dark ? Icons.light_mode : Icons.dark_mode),
            onPressed: () => settings.setDark(!settings.dark),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _BigButton(
              icon: Icons.content_cut,
              label: tr('split'),
              onTap: () async {
                await Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const SplitScreen()));
                _reload();
              },
            ),
            const SizedBox(height: 12),
            _BigButton(
                icon: Icons.menu_book, label: tr('read'), onTap: _pickAndRead),
            const SizedBox(height: 8),
            Text(tr('privacy'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 16),
            Text(tr('recent'), style: Theme.of(context).textTheme.titleMedium),
            const Divider(),
            Expanded(
              child: recents.isEmpty
                  ? Center(child: Text(tr('noRecent')))
                  : ListView.builder(
                      itemCount: recents.length,
                      itemBuilder: (_, i) {
                        final r = recents[i];
                        return ListTile(
                          leading: const Icon(Icons.picture_as_pdf,
                              color: Colors.red),
                          title: Text(r.name,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(formatSize(r.size)),
                          onTap: () => _openRecent(r),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _BigButton(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 90,
      child: FilledButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 36),
        label: Text(label, style: const TextStyle(fontSize: 22)),
      ),
    );
  }
}
