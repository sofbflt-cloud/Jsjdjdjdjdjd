import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Offline image reader for the supplied Madinah Mushaf (Warsh narration).
///
/// Page assets are generated from the original PDF during CI. No Quran text is
/// extracted, OCR'd, retyped or downloaded at runtime.
class WarshMushafReaderScreen extends StatefulWidget {
  const WarshMushafReaderScreen({super.key, this.initialPdfPage = 4});

  /// 1-based page number in the original 576-page source document.
  final int initialPdfPage;

  static const List<int> _surahStartPrintedPages = <int>[
    1, 2, 43, 66, 92, 111, 131, 154, 163, 180, 192, 205, 217, 222,
    229, 234, 247, 258, 266, 276, 286, 295, 304, 312, 321, 328, 338,
    346, 356, 364, 370, 373, 376, 386, 391, 397, 402, 409, 414, 422,
    431, 436, 442, 448, 451, 455, 459, 464, 468, 471, 473, 476, 479,
    481, 484, 487, 491, 495, 498, 501, 504, 506, 507, 509, 510, 512,
    514, 517, 519, 521, 523, 525, 527, 528, 530, 532, 534, 535, 537,
    538, 540, 541, 541, 543, 544, 545, 545, 546, 547, 548, 549, 550,
    550, 551, 551, 552, 552, 553, 554, 554, 555, 555, 556, 556, 556,
    557, 557, 557, 558, 558, 558, 559, 559, 559,
  ];

  static int get surahStartPageCount => _surahStartPrintedPages.length;

  static int printedPageForSurah(int surah) {
    if (surah < 1 || surah > _surahStartPrintedPages.length) {
      throw RangeError.range(surah, 1, _surahStartPrintedPages.length, 'surah');
    }
    return _surahStartPrintedPages[surah - 1];
  }

  static int pdfPageForSurah(int surah) => printedPageForSurah(surah) + 3;

  /// Verified juz start pages copied from the printed headings in this edition.
  static const List<int> _juzStartPrintedPages = <int>[
    3, 22, 39, 56, 73, 88, 108, 121, 143, 158,
    177, 195, 213, 231, 249, 263, 288, 301, 326, 345,
    359, 382, 401, 415, 438, 452, 477, 497, 512, 533,
  ];

  static int get juzStartPageCount => _juzStartPrintedPages.length;

  static int printedPageForJuz(int juz) {
    if (juz < 1 || juz > _juzStartPrintedPages.length) {
      throw RangeError.range(juz, 1, _juzStartPrintedPages.length, 'juz');
    }
    return _juzStartPrintedPages[juz - 1];
  }

  static int pdfPageForJuz(int juz) => printedPageForJuz(juz) + 3;


  @override
  State<WarshMushafReaderScreen> createState() =>
      _WarshMushafReaderScreenState();
}

class _WarshMushafReaderScreenState extends State<WarshMushafReaderScreen> {
  static const int _pageCount = 576;
  static const int _firstQuranPdfPage = 4;
  static const int _lastQuranPdfPage = 562;
  static const int _firstPrintedQuranPage = 1;
  static const String _lastPageKey = 'warsh_madinah_last_page_v1';
  static const String _bookmarksKey = 'warsh_madinah_page_bookmarks_v1';

  static const List<String> _surahNames = <String>[
    'الفاتحة', 'البقرة', 'آل عمران', 'النساء', 'المائدة', 'الأنعام',
    'الأعراف', 'الأنفال', 'التوبة', 'يونس', 'هود', 'يوسف', 'الرعد',
    'إبراهيم', 'الحجر', 'النحل', 'الإسراء', 'الكهف', 'مريم', 'طه',
    'الأنبياء', 'الحج', 'المؤمنون', 'النور', 'الفرقان', 'الشعراء',
    'النمل', 'القصص', 'العنكبوت', 'الروم', 'لقمان', 'السجدة', 'الأحزاب',
    'سبأ', 'فاطر', 'يس', 'الصافات', 'ص', 'الزمر', 'غافر', 'فصلت',
    'الشورى', 'الزخرف', 'الدخان', 'الجاثية', 'الأحقاف', 'محمد', 'الفتح',
    'الحجرات', 'ق', 'الذاريات', 'الطور', 'النجم', 'القمر', 'الرحمن',
    'الواقعة', 'الحديد', 'المجادلة', 'الحشر', 'الممتحنة', 'الصف',
    'الجمعة', 'المنافقون', 'التغابن', 'الطلاق', 'التحريم', 'الملك',
    'القلم', 'الحاقة', 'المعارج', 'نوح', 'الجن', 'المزمل', 'المدثر',
    'القيامة', 'الإنسان', 'المرسلات', 'النبأ', 'النازعات', 'عبس',
    'التكوير', 'الانفطار', 'المطففين', 'الانشقاق', 'البروج', 'الطارق',
    'الأعلى', 'الغاشية', 'الفجر', 'البلد', 'الشمس', 'الليل', 'الضحى',
    'الشرح', 'التين', 'العلق', 'القدر', 'البينة', 'الزلزلة', 'العاديات',
    'القارعة', 'التكاثر', 'العصر', 'الهمزة', 'الفيل', 'قريش', 'الماعون',
    'الكوثر', 'الكافرون', 'النصر', 'المسد', 'الإخلاص', 'الفلق', 'الناس',
  ];

  /// Printed page starts copied from the two original surah-index pages
  /// (PDF pages 574–575). These values are the edition's own 1–559 numbering.

  late final PageController _pageController;
  final Map<int, TransformationController> _zoomControllers =
      <int, TransformationController>{};
  int _currentPdfPage = 4;
  bool _nightMode = false;
  bool _ready = false;
  Set<int> _bookmarks = <int>{};

  TransformationController _zoomControllerForPage(int page) =>
      _zoomControllers.putIfAbsent(page, TransformationController.new);

  bool get _isArabic =>
      Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';

  @override
  void initState() {
    super.initState();
    _currentPdfPage = widget.initialPdfPage.clamp(1, _pageCount).toInt();
    _pageController = PageController();
    _initialize();
  }

  @override
  void dispose() {
    _pageController.dispose();
    for (final TransformationController controller in _zoomControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _initialize() async {
    // Remove only the known obsolete PDF cache. Keep every other app setting,
    // Quran bookmark, reading mark and account/user file untouched.
    try {
      final Directory support = await getApplicationSupportDirectory();
      final File legacyPdf =
          File('${support.path}/quran/warsh_madinah.pdf');
      if (await legacyPdf.exists()) await legacyPdf.delete();
    } catch (_) {
      // The app remains usable if the old cache path is already absent.
    }

    final SharedPreferences preferences =
        await SharedPreferences.getInstance();
    final int savedPage =
        preferences.getInt(_lastPageKey) ?? _currentPdfPage;
    final List<String> savedBookmarks =
        preferences.getStringList(_bookmarksKey) ?? <String>[];
    final Set<int> validBookmarks = <int>{
      for (final String value in savedBookmarks)
        if (int.tryParse(value) case final int page)
          if (page >= 1 && page <= _pageCount) page,
    };

    if (!mounted) return;
    setState(() {
      _currentPdfPage = savedPage.clamp(1, _pageCount).toInt();
      _bookmarks = validBookmarks;
      _ready = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_pageController.hasClients) return;
      _pageController.jumpToPage(_currentPdfPage - 1);
    });
  }

  String _assetForPage(int page) =>
      'assets/warsh_mushaf/page_${page.toString().padLeft(3, '0')}.jpg';

  int? _printedQuranPage(int pdfPage) {
    if (pdfPage < _firstQuranPdfPage || pdfPage > _lastQuranPdfPage) {
      return null;
    }
    return pdfPage - _firstQuranPdfPage + _firstPrintedQuranPage;
  }

  String _pageDescription(int page) {
    final int? printed = _printedQuranPage(page);
    if (printed != null) {
      return _isArabic ? 'صفحة المصحف ${printed}' : 'Mushaf page ${printed}';
    }
    if (page <= 3) {
      return _isArabic ? 'صفحات تمهيدية' : 'Front matter';
    }
    if (page == 574 || page == 575) {
      return _isArabic ? 'فهرس السور الأصلي' : 'Original surah index';
    }
    if (page == 576) {
      return _isArabic ? 'خاتمة المصحف' : 'Colophon';
    }
    return _isArabic ? 'ملحق المصحف' : 'Mushaf appendix';
  }

  Future<void> _saveCurrentPage(int page) async {
    final int safePage = page.clamp(1, _pageCount).toInt();
    setState(() => _currentPdfPage = safePage);
    _zoomControllerForPage(safePage).value = Matrix4.identity();
    final SharedPreferences preferences =
        await SharedPreferences.getInstance();
    await preferences.setInt(_lastPageKey, safePage);
  }

  Future<void> _toggleBookmark() async {
    final Set<int> next = <int>{..._bookmarks};
    final bool removed = !next.add(_currentPdfPage);
    if (removed) next.remove(_currentPdfPage);
    final SharedPreferences preferences =
        await SharedPreferences.getInstance();
    await preferences.setStringList(
      _bookmarksKey,
      (next.toList()..sort()).map((int page) => page.toString()).toList(),
    );
    if (!mounted) return;
    setState(() => _bookmarks = next);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_isArabic
            ? (removed ? 'أزيلت العلامة' : 'أضيفت علامة للصفحة')
            : (removed ? 'Bookmark removed' : 'Page bookmarked')),
        duration: const Duration(milliseconds: 900),
      ),
    );
  }

  Future<void> _showBookmarks() async {
    final List<int> pages = _bookmarks.toList()..sort();
    final int? selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext context) => SafeArea(
        child: SizedBox(
          height: 340,
          child: pages.isEmpty
              ? Center(
                  child: Text(_isArabic
                      ? 'لا توجد علامات محفوظة'
                      : 'No saved page bookmarks'),
                )
              : ListView.builder(
                  itemCount: pages.length,
                  itemBuilder: (BuildContext context, int index) {
                    final int page = pages[index];
                    final int? printed = _printedQuranPage(page);
                    return ListTile(
                      leading: const Icon(Icons.bookmark),
                      title: Text(_isArabic
                          ? 'الصفحة ${printed ?? page}'
                          : 'Page ${printed ?? page}'),
                      subtitle: Text(_pageDescription(page)),
                      trailing: IconButton(
                        tooltip: _isArabic ? 'حذف العلامة' : 'Remove bookmark',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => Navigator.of(context).pop(-page),
                      ),
                      onTap: () => Navigator.of(context).pop(page),
                    );
                  },
                ),
        ),
      ),
    );
    if (selected == null) return;
    if (selected < 0) {
      final int pageToRemove = -selected;
      final Set<int> next = <int>{..._bookmarks}..remove(pageToRemove);
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      await preferences.setStringList(
        _bookmarksKey,
        (next.toList()..sort()).map((int page) => page.toString()).toList(),
      );
      if (mounted) setState(() => _bookmarks = next);
      return;
    }
    _goToPdfPage(selected);
  }

  void _goToPdfPage(int page) {
    final int target = page.clamp(1, _pageCount).toInt();
    _pageController.animateToPage(
      target - 1,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _showSurahIndex() async {
    final int? selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.78,
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _isArabic ? 'فهرس السور — رواية ورش' : 'Surah index — Warsh',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              Expanded(
                child: ListView.separated(
                  itemCount: _surahNames.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (BuildContext context, int index) {
                    final int printedPage = WarshMushafReaderScreen._surahStartPrintedPages[index];
                    final int pdfPage = printedPage + 3;
                    return ListTile(
                      leading: CircleAvatar(
                        child: Text((index + 1).toString()),
                      ),
                      title: Text(_surahNames[index]),
                      subtitle: Text(_isArabic
                          ? 'صفحة ${printedPage}'
                          : 'Page ${printedPage}'),
                      trailing: const Icon(Icons.chevron_left),
                      onTap: () => Navigator.of(context).pop(pdfPage),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (selected != null) _goToPdfPage(selected);
  }

  Future<void> _showJuzIndex() async {
    final int? selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.78,
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _isArabic ? 'فهرس الأجزاء — رواية ورش' : 'Juz index — Warsh',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              Expanded(
                child: ListView.separated(
                  itemCount: WarshMushafReaderScreen.juzStartPageCount,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (BuildContext context, int index) {
                    final int juz = index + 1;
                    final int printedPage =
                        WarshMushafReaderScreen.printedPageForJuz(juz);
                    return ListTile(
                      leading: CircleAvatar(child: Text(juz.toString())),
                      title: Text(_isArabic ? 'الجزء ${juz}' : 'Juz ${juz}'),
                      subtitle: Text(_isArabic
                          ? 'صفحة ${printedPage}'
                          : 'Page ${printedPage}'),
                      trailing: const Icon(Icons.chevron_left),
                      onTap: () => Navigator.of(context).pop(
                        WarshMushafReaderScreen.pdfPageForJuz(juz),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (selected != null) _goToPdfPage(selected);
  }

  Future<void> _goToPageDialog() async {
    final int? selected = await showDialog<int>(
      context: context,
      builder: (BuildContext context) => SimpleDialog(
        title: Text(_isArabic ? 'الانتقال إلى صفحة' : 'Go to page'),
        children: <Widget>[
          SizedBox(
            height: 420,
            width: 320,
            child: ListView.builder(
              itemCount: _pageCount,
              itemBuilder: (BuildContext context, int index) {
                final int page = index + 1;
                final int? printed = _printedQuranPage(page);
                return ListTile(
                  dense: true,
                  selected: page == _currentPdfPage,
                  title: Text(_isArabic
                      ? 'صفحة ${printed ?? page}'
                      : 'Page ${printed ?? page}'),
                  subtitle: printed == null ? Text(_pageDescription(page)) : null,
                  onTap: () => Navigator.of(context).pop(page),
                );
              },
            ),
          ),
        ],
      ),
    );
    if (selected != null) _goToPdfPage(selected);
  }

  void _previousPage() {
    if (_currentPdfPage > 1) _goToPdfPage(_currentPdfPage - 1);
  }

  void _nextPage() {
    if (_currentPdfPage < _pageCount) _goToPdfPage(_currentPdfPage + 1);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final int? printedPage = _printedQuranPage(_currentPdfPage);
    final Color background = _nightMode
        ? const Color(0xFF101010)
        : theme.scaffoldBackgroundColor;
    final bool bookmarked = _bookmarks.contains(_currentPdfPage);

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        title: Text(_isArabic ? 'مصحف المدينة — ورش' : 'Madinah Mushaf — Warsh'),
        actions: <Widget>[
          IconButton(
            tooltip: _isArabic ? 'فهرس السور' : 'Surah index',
            onPressed: _showSurahIndex,
            icon: const Icon(Icons.list_alt),
          ),
          IconButton(
            tooltip: _isArabic ? 'فهرس الأجزاء' : 'Juz index',
            onPressed: _showJuzIndex,
            icon: const Icon(Icons.menu_book_outlined),
          ),
          IconButton(
            tooltip: _isArabic ? 'علامة الصفحة' : 'Bookmark page',
            onPressed: _toggleBookmark,
            icon: Icon(bookmarked ? Icons.bookmark : Icons.bookmark_border),
          ),
          IconButton(
            tooltip: _isArabic ? 'العلامات المحفوظة' : 'Saved bookmarks',
            onPressed: _showBookmarks,
            icon: const Icon(Icons.collections_bookmark_outlined),
          ),
          IconButton(
            tooltip: _isArabic ? 'الوضع الليلي' : 'Night mode',
            onPressed: () => setState(() => _nightMode = !_nightMode),
            icon: Icon(_nightMode ? Icons.light_mode : Icons.dark_mode),
          ),
        ],
      ),
      body: !_ready
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: <Widget>[
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    reverse: !_isArabic,
                    itemCount: _pageCount,
                    onPageChanged: (int index) =>
                        _saveCurrentPage(index + 1),
                    itemBuilder: (BuildContext context, int index) {
                      final int page = index + 1;
                      final Widget image = InteractiveViewer(
                        transformationController: _zoomControllerForPage(page),
                        minScale: 1,
                        maxScale: 4.5,
                        boundaryMargin: const EdgeInsets.all(24),
                        child: Semantics(
                          image: true,
                          label: _pageDescription(page),
                          child: ClipRect(
                            child: Transform.scale(
                              scale: 1.06,
                              child: SizedBox.expand(
                                child: Image.asset(
                              _assetForPage(page),
                              fit: BoxFit.contain,
                              alignment: Alignment.center,
                              filterQuality: FilterQuality.high,
                              errorBuilder: (context, error, stackTrace) =>
                                Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  _isArabic
                                      ? 'صور المصحف غير موجودة في هذه النسخة. أعد بناء التطبيق مع خطوة تجهيز صور ورش.'
                                      : 'Mushaf images are missing from this build. Rebuild the app with the Warsh image preparation step.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyLarge,
                                ),
                              ),
                                ),
                              ),
                            ),
                          ),
                        ),
                          ),
                        ),
                      );
                      if (!_nightMode) {
                        return ColoredBox(color: background, child: image);
                      }
                      return ColoredBox(
                        color: background,
                        child: ColorFiltered(
                          colorFilter: const ColorFilter.matrix(<double>[
                            -1, 0, 0, 0, 255,
                            0, -1, 0, 0, 255,
                            0, 0, -1, 0, 255,
                            0, 0, 0, 1, 0,
                          ]),
                          child: image,
                        ),
                      );
                    },
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    decoration: BoxDecoration(
                      color: _nightMode
                          ? const Color(0xFF1A1A1A)
                          : theme.colorScheme.surface,
                      border: Border(
                        top: BorderSide(
                          color: theme.dividerColor.withOpacity(0.4),
                        ),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            IconButton(
                              tooltip: _isArabic ? 'الصفحة السابقة' : 'Previous page',
                              onPressed: _currentPdfPage > 1 ? _previousPage : null,
                              icon: const Icon(Icons.chevron_right),
                            ),
                            Expanded(
                              child: Slider(
                                min: 1,
                                max: _pageCount.toDouble(),
                                divisions: _pageCount - 1,
                                value: _currentPdfPage.toDouble(),
                                onChanged: (double value) {
                                  final int target = value.round().clamp(1, _pageCount).toInt();
                                  if (_pageController.hasClients) {
                                    _pageController.jumpToPage(target - 1);
                                  }
                                },
                              ),
                            ),
                            IconButton(
                              tooltip: _isArabic ? 'الصفحة التالية' : 'Next page',
                              onPressed: _currentPdfPage < _pageCount
                                  ? _nextPage
                                  : null,
                              icon: const Icon(Icons.chevron_left),
                            ),
                          ],
                        ),
                        Row(
                          children: <Widget>[
                            TextButton.icon(
                              onPressed: _goToPageDialog,
                              icon: const Icon(Icons.grid_view, size: 17),
                              label: Text(_isArabic ? 'انتقال' : 'Go to'),
                            ),
                            const Spacer(),
                            Text(
                              printedPage == null
                                  ? _pageDescription(_currentPdfPage)
                                  : (_isArabic
                                      ? 'صفحة ${printedPage} من 559'
                                      : 'Page ${printedPage} of 559'),
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: _nightMode
                                    ? Colors.white70
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const Spacer(),
                            TextButton(
                              onPressed: () =>
                                  _zoomControllerForPage(_currentPdfPage).value =
                                      Matrix4.identity(),
                              child: Text(_isArabic ? 'إعادة التكبير' : 'Reset zoom'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
