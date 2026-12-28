import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Progress for the known, integrity-pinned Warsh PDF.
///
/// Some HTTP file hosts use chunked transfer and report no Content-Length.
/// When that happens the expected file size is the reliable denominator.
double mushafDownloadProgress({
  required int receivedBytes,
  required int reportedTotalBytes,
  required int expectedBytes,
}) {
  final int totalBytes =
      reportedTotalBytes > 0 ? reportedTotalBytes : expectedBytes;
  if (totalBytes <= 0 || receivedBytes <= 0) return 0;
  return (receivedBytes / totalBytes).clamp(0.0, 1.0).toDouble();
}

/// The complete Madinah Mushaf, Warsh narration, kept in private app storage.
class QuranPdfReaderScreen extends StatefulWidget {
  const QuranPdfReaderScreen({super.key});

  @override
  State<QuranPdfReaderScreen> createState() => _QuranPdfReaderScreenState();
}

class _QuranPdfReaderScreenState extends State<QuranPdfReaderScreen> {
  static const String _pdfUrl =
      'https://www.islamdoc.com/Coran/WARSH__MADINAH.pdf';
  static const int _expectedBytes = 153106439;
  static const int _pageCount = 576;
  static const String _expectedSha256 =
      '659cc4454e56b05aadc83dc2ca512c073d80ffad376071bcc7b1ff9aa59bff50';
  static const String _lastPageKey = 'warsh_madinah_last_page_v1';

  bool _checkingLocal = true;
  bool _downloading = false;
  double _progress = 0;
  int _receivedBytes = 0;
  int? _totalBytes;
  int _currentPage = 1;
  String? _error;
  CancelToken? _cancelToken;
  PdfControllerPinch? _controller;

  bool get _arabic =>
      Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';

  @override
  void initState() {
    super.initState();
    _checkLocalCopy();
  }

  @override
  void dispose() {
    _cancelToken?.cancel('Reader closed');
    _controller?.dispose();
    super.dispose();
  }

  Future<File> _targetFile() async {
    final Directory appDirectory = await getApplicationSupportDirectory();
    final Directory quranDirectory =
        Directory('${appDirectory.path}/quran');
    await quranDirectory.create(recursive: true);
    return File('${quranDirectory.path}/warsh_madinah.pdf');
  }

  Future<void> _checkLocalCopy() async {
    try {
      final File file = await _targetFile();
      if (await file.exists() && await file.length() == _expectedBytes) {
        final List<int> header = await file.openRead(0, 5).fold<List<int>>(
          <int>[],
          (List<int> bytes, List<int> chunk) => bytes..addAll(chunk),
        );
        if (String.fromCharCodes(header) == '%PDF-') {
          await _openReader(file.path);
          return;
        }
      }
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      _error = _arabic
          ? 'تعذّر فتح النسخة المحفوظة. يمكنك إعادة تنزيل المصحف.'
          : 'The saved copy could not be opened. You can download it again.';
    } finally {
      if (mounted) {
        setState(() => _checkingLocal = false);
      }
    }
  }

  Future<void> _openReader(String path) async {
    final SharedPreferences preferences =
        await SharedPreferences.getInstance();
    final int savedPage = preferences.getInt(_lastPageKey) ?? 1;
    final int initialPage = savedPage.clamp(1, _pageCount).toInt();
    final PdfDocument document = await PdfDocument.openFile(path);

    if (document.pagesCount != _pageCount) {
      final int actualPages = document.pagesCount;
      await document.close();
      throw StateError(
        'Expected $_pageCount pages in the Warsh Mushaf, found $actualPages.',
      );
    }

    final PdfControllerPinch controller = PdfControllerPinch(
      document: Future<PdfDocument>.value(document),
      initialPage: initialPage,
    );
    if (!mounted) {
      controller.dispose();
      return;
    }

    setState(() {
      _currentPage = initialPage;
      _controller = controller;
      _error = null;
    });
  }

  Future<void> _rememberPage(int page) async {
    final SharedPreferences preferences =
        await SharedPreferences.getInstance();
    await preferences.setInt(_lastPageKey, page);
  }

  Future<void> _downloadMushaf() async {
    if (_downloading) return;

    setState(() {
      _downloading = true;
      _progress = 0;
      _receivedBytes = 0;
      _totalBytes = null;
      _error = null;
    });

    final CancelToken cancelToken = CancelToken();
    _cancelToken = cancelToken;
    File? partialFile;

    try {
      final File destination = await _targetFile();
      partialFile = File('${destination.path}.part');
      if (await partialFile.exists()) {
        await partialFile.delete();
      }

      final Dio dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 45),
          // Treat a stalled response as a recoverable network error rather
          // than leaving the user on "Connecting…" for half an hour.
          receiveTimeout: const Duration(minutes: 2),
          followRedirects: true,
          maxRedirects: 8,
          headers: const <String, String>{
            'Accept': 'application/pdf',
            // The verified PDF has a fixed byte length and SHA-256. Disable
            // transparent compression so the downloaded bytes match that
            // published identity on servers that otherwise gzip responses.
            'Accept-Encoding': 'identity',
            'Cache-Control': 'no-cache',
            'User-Agent': 'Rafeeqak-Android/1.2.2',
          },
        ),
      );

      await dio.download(
        _pdfUrl,
        partialFile.path,
        cancelToken: cancelToken,
        deleteOnError: true,
        onReceiveProgress: (int received, int total) {
          if (!mounted) return;
          setState(() {
            _receivedBytes = received;
            // Some file hosts use chunked transfer and omit Content-Length.
            // This Mushaf's expected byte count is independently pinned below,
            // so use it as the progress denominator instead of showing
            // "Connecting…" for the entire download.
            _totalBytes = total > 0 ? total : _expectedBytes;
            _progress = mushafDownloadProgress(
              receivedBytes: received,
              reportedTotalBytes: total,
              expectedBytes: _expectedBytes,
            );
          });
        },
      );

      final int actualSize = await partialFile.length();
      if (actualSize != _expectedBytes) {
        throw StateError(
          'PDF size mismatch: expected $_expectedBytes bytes, got $actualSize.',
        );
      }

      final List<int> header = await partialFile.openRead(0, 5).fold<List<int>>(
        <int>[],
        (List<int> bytes, List<int> chunk) => bytes..addAll(chunk),
      );
      if (String.fromCharCodes(header) != '%PDF-') {
        throw const FormatException('The downloaded file is not a PDF.');
      }

      final Digest digest = await sha256.bind(partialFile.openRead()).first;
      if (digest.toString() != _expectedSha256) {
        throw StateError('The downloaded Mushaf failed its SHA-256 check.');
      }

      final PdfDocument verificationDocument =
          await PdfDocument.openFile(partialFile.path);
      final int actualPages = verificationDocument.pagesCount;
      await verificationDocument.close();
      if (actualPages != _pageCount) {
        throw StateError(
          'Expected $_pageCount PDF pages, found $actualPages.',
        );
      }

      if (await destination.exists()) {
        await destination.delete();
      }
      final File savedFile = await partialFile.rename(destination.path);
      partialFile = null;
      await _openReader(savedFile.path);
    } on DioException catch (error) {
      debugPrint(
        'Warsh Mushaf network error: ${error.type}; '
        'HTTP ${error.response?.statusCode ?? 'n/a'}; ${error.message}',
      );
      if (CancelToken.isCancel(error)) {
        _error = _arabic ? 'تم إلغاء التنزيل.' : 'Download cancelled.';
      } else if (error.type == DioExceptionType.receiveTimeout) {
        _error = _arabic
            ? 'توقف مصدر المصحف عن إرسال البيانات. تحقق من الاتصال ثم أعد المحاولة.'
            : 'The Mushaf source stopped sending data. Check the connection and retry.';
      } else {
        _error = _arabic
            ? 'تعذّر تنزيل المصحف. تحقق من الإنترنت ثم أعد المحاولة.'
            : 'The download failed. Check your internet connection and retry.';
      }
    } catch (error, stackTrace) {
      debugPrint('Warsh Mushaf download/verification failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      _error = _arabic
          ? 'تعذّر التحقق من ملف المصحف. لم تُحفظ نسخة غير مكتملة.'
          : 'The Mushaf could not be verified. An incomplete copy was not saved.';
    } finally {
      try {
        if (partialFile != null && await partialFile.exists()) {
          await partialFile.delete();
        }
      } catch (cleanupError) {
        // A cleanup failure must not leave the page permanently in its
        // downloading state. The next attempt removes the stale .part file.
        debugPrint('Could not remove partial Warsh Mushaf file: $cleanupError');
      }
      _cancelToken = null;
      if (mounted) {
        setState(() => _downloading = false);
      }
    }
  }

  void _cancelDownload() {
    _cancelToken?.cancel('Cancelled by user');
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String title = _arabic ? 'القرآن الكريم' : 'The Holy Quran';
    final int progressPercent = (_progress * 100).round();
    final bool receivedData = _receivedBytes > 0;
    final double downloadedMiB = _receivedBytes / (1024 * 1024);
    final double totalMiB =
        (_totalBytes ?? _expectedBytes) / (1024 * 1024);

    if (_checkingLocal) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final PdfControllerPinch? controller = _controller;
    if (controller != null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(title),
          actions: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 16),
              child: Center(
                child: Semantics(
                  label: _arabic
                      ? 'الصفحة $_currentPage من $_pageCount'
                      : 'Page $_currentPage of $_pageCount',
                  child: Text(
                    '$_currentPage / $_pageCount',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ),
            ),
          ],
        ),
        body: PdfViewPinch(
          controller: controller,
          scrollDirection: Axis.vertical,
          onPageChanged: (int page) {
            if (!mounted) return;
            setState(() => _currentPage = page);
            unawaited(_rememberPage(page));
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 104,
                    height: 104,
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: const Icon(
                      Icons.menu_book_rounded,
                      color: Color(0xFFD7D7D7),
                      size: 58,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    _arabic ? 'مصحف المدينة النبوية' : 'Madinah Mushaf',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _arabic
                        ? 'رواية ورش عن نافع · 576 صفحة'
                        : 'Warsh narration · 576 pages',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _arabic
                        ? 'حمّل المصحف مرة واحدة (حوالي 146 ميغابايت). سيُحفظ داخل التطبيق ويعمل دون إنترنت في المرات القادمة.'
                        : 'Download the complete 146 MB Mushaf once. It will be saved inside the app and available offline next time.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(height: 1.6),
                  ),
                  const SizedBox(height: 24),
                  if (_downloading) ...<Widget>[
                    LinearProgressIndicator(
                      value: receivedData ? _progress : null,
                      minHeight: 7,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      !receivedData
                          ? (_arabic ? 'جارٍ الاتصال بالمصدر...' : 'Connecting to source...')
                          : (_arabic
                              ? 'جارٍ تنزيل المصحف · ${downloadedMiB.toStringAsFixed(1)} / ${totalMiB.toStringAsFixed(1)} ميغابايت · $progressPercent٪'
                              : 'Downloading Mushaf · ${downloadedMiB.toStringAsFixed(1)} / ${totalMiB.toStringAsFixed(1)} MiB · $progressPercent%'),
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: _cancelDownload,
                      icon: const Icon(Icons.close),
                      label: Text(
                        _arabic ? 'إلغاء التنزيل' : 'Cancel download',
                      ),
                    ),
                  ] else ...<Widget>[
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _downloadMushaf,
                        icon: const Icon(Icons.download_rounded),
                        label: Text(
                          _arabic
                              ? 'تنزيل المصحف الآن · 146 MB'
                              : 'Download Mushaf · 146 MB',
                        ),
                      ),
                    ),
                  ],
                  if (_error != null) ...<Widget>[
                    const SizedBox(height: 16),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Text(
                    _arabic
                        ? 'يتم التحقق من سلامة الملف وعدد صفحاته قبل فتحه.'
                        : 'The file integrity and page count are checked before opening.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
