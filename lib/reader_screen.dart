// Reader screen: PDFium viewer (pdfrx) with search, thumbnails, bookmarks,
// night mode, jump to page, single-page / continuous mode, remembers last page.
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'native.dart';
import 'recents.dart';
import 'strings.dart';

class ReaderScreen extends StatefulWidget {
  final PdfFile file;
  const ReaderScreen({super.key, required this.file});
  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  final controller = PdfViewerController();
  late final PdfTextSearcher searcher = PdfTextSearcher(controller)
    ..addListener(() { if (mounted) setState(() {}); });

  int initialPage = 1;
  bool loadedPage = false;
  bool night = false;
  bool paged = false; // false = continuous scroll, true = swipe page by page
  bool searching = false;
  int page = 1;
  PdfDocument? doc;
  List<PdfOutlineNode> outline = [];
  late String path = widget.file.path;
  bool triedCopy = false; // true after we switched to a cached copy of the file

  @override
  void initState() {
    super.initState();
    Recents.lastPage(widget.file.uri).then((p) {
      if (mounted) setState(() { initialPage = p; page = p; loadedPage = true; });
    });
  }

  @override
  void dispose() {
    searcher.dispose();
    super.dispose();
  }

  Future<String?> _askPassword() async {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text(tr('password')),
        content: TextField(
            controller: c, obscureText: true, autofocus: true,
            decoration: InputDecoration(hintText: tr('enterPassword'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, c.text), child: Text(tr('ok'))),
        ],
      ),
    );
  }

  Future<void> _jump() async {
    final c = TextEditingController();
    final n = await showDialog<int>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(tr('goTo')),
        content: TextField(
            controller: c, autofocus: true, keyboardType: TextInputType.number,
            decoration: InputDecoration(hintText: '1 - ${controller.pageCount}')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(context, int.tryParse(c.text)),
              child: Text(tr('go'))),
        ],
      ),
    );
    if (n != null && n >= 1 && n <= controller.pageCount) {
      controller.goToPage(pageNumber: n);
    }
  }

  // Page-by-page layout: pages are placed side by side, user swipes sideways.
  PdfPageLayout _horizontalLayout(List<PdfPage> pages, PdfViewerParams params) {
    final height = pages.fold<double>(0, (m, p) => max(m, p.height)) + params.margin * 2;
    final rects = <Rect>[];
    var x = params.margin;
    for (final p in pages) {
      rects.add(Rect.fromLTWH(x, (height - p.height) / 2, p.width, p.height));
      x += p.width + params.margin;
    }
    return PdfPageLayout(pageLayouts: rects, documentSize: Size(x, height));
  }

  @override
  Widget build(BuildContext context) {
    if (!loadedPage) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    Widget viewer = PdfViewer.file(
      path,
      controller: controller,
      passwordProvider: _askPassword,
      params: PdfViewerParams(
        // Memory cap for rendered pages (about 150 MB). Old pages are freed.
        maxImageBytesCachedOnMemory: 150 * 1024 * 1024,
        calculateInitialPageNumber: (d, c) => initialPage,
        layoutPages: paged ? _horizontalLayout : null,
        pagePaintCallbacks: [searcher.pageTextMatchPaintCallback],
        onViewerReady: (d, c) async {
          doc = d;
          final o = await d.loadOutline();
          if (mounted) setState(() => outline = o);
        },
        onPageChanged: (p) {
          if (p == null) return;
          Recents.saveLastPage(widget.file.uri, p);
          if (mounted) setState(() => page = p);
        },
        errorBannerBuilder: (ctx, error, stack, ref) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${tr('corrupt')}\n\n$error', textAlign: TextAlign.center),
                if (!triedCopy) ...[
                  const SizedBox(height: 16),
                  // Backup plan: open a copy of the file from app cache.
                  FilledButton(
                    onPressed: () async {
                      final p = await Native.copyToCache(widget.file.uri);
                      if (mounted) setState(() { path = p; triedCopy = true; });
                    },
                    child: Text(tr('retryCopy')),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    // Night mode = invert colors.
    if (night) {
      viewer = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          -1, 0, 0, 0, 255,
          0, -1, 0, 0, 255,
          0, 0, -1, 0, 255,
          0, 0, 0, 1, 0,
        ]),
        child: viewer,
      );
    }

    final count = controller.isReady ? controller.pageCount : 0;

    return Scaffold(
      appBar: AppBar(
        title: searching
            ? TextField(
                autofocus: true,
                decoration: InputDecoration(hintText: tr('search'), border: InputBorder.none),
                onSubmitted: (t) => searcher.startTextSearch(t),
              )
            : Text(widget.file.name, overflow: TextOverflow.ellipsis),
        actions: [
          if (searching && searcher.hasMatches) ...[
            Center(child: Text('${searcher.currentIndex != null ? searcher.currentIndex! + 1 : 0}/${searcher.matches.length}')),
            IconButton(icon: const Icon(Icons.keyboard_arrow_up), onPressed: searcher.goToPrevMatch),
            IconButton(icon: const Icon(Icons.keyboard_arrow_down), onPressed: searcher.goToNextMatch),
          ],
          IconButton(
            icon: Icon(searching ? Icons.close : Icons.search),
            onPressed: () => setState(() {
              searching = !searching;
              if (!searching) searcher.resetTextSearch();
            }),
          ),
          IconButton(icon: const Icon(Icons.dark_mode), tooltip: tr('night'),
              onPressed: () => setState(() => night = !night)),
          IconButton(
              icon: Icon(paged ? Icons.view_carousel : Icons.view_day),
              tooltip: paged ? tr('scroll') : tr('swipe'),
              onPressed: () => setState(() => paged = !paged)),
          Builder(
            builder: (ctx) => IconButton(
                icon: const Icon(Icons.menu_open),
                onPressed: () => Scaffold.of(ctx).openEndDrawer()),
          ),
        ],
      ),
      endDrawer: Drawer(
        width: 300,
        child: DefaultTabController(
          length: 2,
          child: Column(children: [
            SafeArea(
              bottom: false,
              child: TabBar(tabs: [Tab(text: tr('thumbs')), Tab(text: tr('outline'))]),
            ),
            Expanded(
              child: TabBarView(children: [
                // Thumbnails are drawn lazily (only when scrolled into view), low quality.
                doc == null
                    ? const SizedBox()
                    : ListView.builder(
                        itemCount: doc!.pages.length,
                        itemBuilder: (_, i) => InkWell(
                          onTap: () {
                            Navigator.pop(context);
                            controller.goToPage(pageNumber: i + 1);
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Column(children: [
                              SizedBox(
                                height: 180,
                                child: PdfPageView(
                                    document: doc, pageNumber: i + 1, maximumDpi: 40),
                              ),
                              Text('${i + 1}'),
                            ]),
                          ),
                        ),
                      ),
                outline.isEmpty
                    ? Center(child: Text(tr('noOutline')))
                    : ListView(children: _outlineTiles(outline, 0)),
              ]),
            ),
          ]),
        ),
      ),
      body: viewer,
      bottomNavigationBar: BottomAppBar(
        height: 56,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          TextButton(
            onPressed: _jump,
            child: Text('$page / $count', style: const TextStyle(fontSize: 18)),
          ),
        ]),
      ),
    );
  }

  List<Widget> _outlineTiles(List<PdfOutlineNode> nodes, int level) {
    final out = <Widget>[];
    for (final n in nodes) {
      out.add(ListTile(
        contentPadding: EdgeInsets.only(left: 16.0 + level * 16, right: 8),
        title: Text(n.title),
        dense: true,
        onTap: () {
          Navigator.pop(context);
          if (n.dest != null) controller.goToDest(n.dest);
        },
      ));
      out.addAll(_outlineTiles(n.children, level + 1));
    }
    return out;
  }
}
