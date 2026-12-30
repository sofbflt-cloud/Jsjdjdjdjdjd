import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'quran_audio_catalog.dart';

enum QuranDownloadStatus { queued, downloading, paused, completed, failed }

class QuranDownloadTask {
  QuranDownloadTask({
    required this.storageKey,
    required this.reciter,
    required this.surahId,
    required this.priorityHigh,
    this.status = QuranDownloadStatus.queued,
  });

  final String storageKey;
  final QuranReciter reciter;
  final int surahId;
  final bool priorityHigh;
  QuranDownloadStatus status;
  int bytesReceived = 0;
  int totalBytes = 0;
  int retryCount = 0;
  String? error;
  CancelToken? cancelToken;

  double get progress => totalBytes <= 0
      ? 0
      : (bytesReceived / totalBytes).clamp(0.0, 1.0).toDouble();
}

class QuranAudioDownloadManager extends ChangeNotifier {
  QuranAudioDownloadManager._();

  static final QuranAudioDownloadManager instance =
      QuranAudioDownloadManager._();

  static const int concurrencyLimit = 2;
  static const int maxRetries = 3;
  static const String _manifestKey = 'quran_audio_download_manifest_v1';

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 25),
    receiveTimeout: const Duration(minutes: 8),
    sendTimeout: const Duration(seconds: 25),
  ));
  final Map<String, QuranDownloadTask> _tasks = <String, QuranDownloadTask>{};
  final List<String> _queue = <String>[];
  final Set<String> _running = <String>{};
  Map<String, Map<String, dynamic>> _manifest =
      <String, Map<String, dynamic>>{};

  Directory? _directory;
  bool _initialized = false;
  bool _paused = false;
  int _activeDownloads = 0;

  Map<String, QuranDownloadTask> get tasks =>
      Map<String, QuranDownloadTask>.unmodifiable(_tasks);
  bool get isPaused => _paused;
  int get queuedCount => _queue.length;

  static String storageKey(String reciterId, int surahId) {
    return sha256
        .convert(utf8.encode('quran-audio|' + reciterId + '|surah|' + surahId.toString()))
        .toString();
  }

  Future<void> initialize() async {
    if (_initialized) return;
    final Directory support = await getApplicationSupportDirectory();
    _directory = Directory(p.join(support.path, 'quran_audio'));
    await _directory!.create(recursive: true);
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    final String? raw = preferences.getString(_manifestKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final dynamic decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          _manifest = decoded.map((String key, dynamic value) =>
              MapEntry<String, Map<String, dynamic>>(
                key,
                Map<String, dynamic>.from(value as Map),
              ));
        }
      } catch (_) {
        _manifest = <String, Map<String, dynamic>>{};
        await preferences.remove(_manifestKey);
      }
    }
    _initialized = true;
    notifyListeners();
  }

  Future<void> _saveManifest() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    await preferences.setString(_manifestKey, jsonEncode(_manifest));
  }

  Future<String?> resolveLocal(QuranReciter reciter, int surahId) async {
    await initialize();
    final String key = storageKey(reciter.id, surahId);
    final Map<String, dynamic>? entry = _manifest[key];
    if (entry == null) return null;
    final String? localPath = entry['localPath'] as String?;
    final String? expectedHash = entry['sha256'] as String?;
    final int expectedBytes = (entry['bytes'] as num?)?.toInt() ?? 0;
    if (localPath == null || expectedHash == null || expectedBytes <= 0) {
      await _removeStaleEntry(key, localPath);
      return null;
    }
    final File file = File(localPath);
    if (!await file.exists()) {
      await _removeStaleEntry(key, localPath);
      return null;
    }
    try {
      final int actualBytes = await file.length();
      final String actualHash =
          (await sha256.bind(file.openRead()).first).toString();
      if (actualBytes == expectedBytes && actualHash == expectedHash) {
        return file.path;
      }
    } catch (_) {
      // Corrupt or unreadable cached files are never used for playback.
    }
    await _removeStaleEntry(key, localPath);
    return null;
  }

  Future<void> _removeStaleEntry(String key, String? path) async {
    if (path != null) {
      final File file = File(path);
      if (await file.exists()) {
        await file.delete().catchError((Object _) => file);
      }
    }
    _manifest.remove(key);
    await _saveManifest();
  }

  Future<void> enqueueSurah(
    QuranReciter reciter,
    int surahId, {
    bool priorityHigh = true,
  }) async {
    if (surahId < 1 || surahId > 114) {
      throw RangeError.range(surahId, 1, 114, 'surahId');
    }
    await initialize();
    if (!reciter.supportsSurah(surahId) ||
        reciter.audioUrlsForSurah(surahId).isEmpty) return;
    final String key = storageKey(reciter.id, surahId);
    if (await resolveLocal(reciter, surahId) != null) return;
    final QuranDownloadTask? existing = _tasks[key];
    if (existing != null &&
        existing.status != QuranDownloadStatus.failed &&
        existing.status != QuranDownloadStatus.completed) return;
    final QuranDownloadTask task = QuranDownloadTask(
      storageKey: key,
      reciter: reciter,
      surahId: surahId,
      priorityHigh: priorityHigh,
    );
    _tasks[key] = task;
    if (priorityHigh) {
      _queue.insert(0, key);
    } else {
      _queue.add(key);
    }
    notifyListeners();
    _pump();
  }

  Future<void> enqueueFullQuran(QuranReciter reciter) async {
    await initialize();
    final List<int> ids = reciter.surahNumbers.isEmpty
        ? List<int>.generate(114, (int index) => index + 1)
        : reciter.surahNumbers;
    for (final int id in ids) {
      await enqueueSurah(reciter, id, priorityHigh: false);
    }
    _pump();
  }

  void _pump() {
    if (_paused || !_initialized) return;
    while (_activeDownloads < concurrencyLimit && _queue.isNotEmpty) {
      final String key = _queue.removeAt(0);
      final QuranDownloadTask? task = _tasks[key];
      if (task == null ||
          _running.contains(key) ||
          task.status == QuranDownloadStatus.completed) continue;
      _running.add(key);
      _activeDownloads++;
      task.status = QuranDownloadStatus.downloading;
      notifyListeners();
      unawaited(_runTask(task).whenComplete(() {
        _activeDownloads--;
        _running.remove(key);
        task.cancelToken = null;
        if (identical(_tasks[key], task) &&
            !_paused &&
            task.status == QuranDownloadStatus.paused &&
            !_queue.contains(key)) {
          task.status = QuranDownloadStatus.queued;
          _queue.insert(0, key);
        }
        _pump();
      }));
    }
  }

  Future<void> _runTask(QuranDownloadTask task) async {
    final Directory directory = _directory!;
    final File partial = File(p.join(directory.path, task.storageKey + '.part'));
    final File completed = File(p.join(directory.path, task.storageKey + '.mp3'));
    final File sourceMarker = File(partial.path + '.source');
    Object? lastFailure;
    final List<String> urls = task.reciter.audioUrlsForSurah(task.surahId);
    for (int attempt = task.retryCount; attempt < maxRetries; attempt++) {
      if (_paused) {
        task.status = QuranDownloadStatus.paused;
        notifyListeners();
        return;
      }
      if (attempt > 0) {
        await Future<void>.delayed(
          Duration(seconds: 1 << (attempt - 1)),
        );
        if (_paused) {
          task.status = QuranDownloadStatus.paused;
          notifyListeners();
          return;
        }
      }
      for (int sourceIndex = 0; sourceIndex < urls.length; sourceIndex++) {
        try {
          await _transfer(task, urls[sourceIndex], partial);
          final int length = await partial.length();
          if (length <= 0) throw StateError('The audio response was empty.');
          final String checksum =
              (await sha256.bind(partial.openRead()).first).toString();
          if (await completed.exists()) await completed.delete();
          final File saved = await partial.rename(completed.path);
          if (await sourceMarker.exists()) await sourceMarker.delete();
          _manifest[task.storageKey] = <String, dynamic>{
            'reciterId': task.reciter.id,
            'surahId': task.surahId,
            'localPath': saved.path,
            'bytes': length,
            'sha256': checksum,
            'completedAt': DateTime.now().toUtc().toIso8601String(),
          };
          await _saveManifest();
          task
            ..status = QuranDownloadStatus.completed
            ..bytesReceived = length
            ..totalBytes = length
            ..error = null;
          notifyListeners();
          return;
        } catch (error) {
          lastFailure = error;
          if (_paused ||
              (error is DioException && CancelToken.isCancel(error))) {
            task.status = QuranDownloadStatus.paused;
            notifyListeners();
            return;
          }
          // A different source may not be byte-identical; never mix its ranges.
          if (sourceIndex + 1 < urls.length && await partial.exists()) {
            await partial.writeAsBytes(<int>[], flush: true);
            task.bytesReceived = 0;
          }
        }
      }
      task.retryCount = attempt + 1;
    }
    task
      ..status = QuranDownloadStatus.failed
      ..error = _friendlyError(lastFailure);
    notifyListeners();
  }

  Future<void> _transfer(QuranDownloadTask task, String url, File partial) async {
    final File sourceMarker = File(partial.path + '.source');
    int offset = await partial.exists() ? await partial.length() : 0;
    String? partialSource;
    if (await sourceMarker.exists()) {
      partialSource = (await sourceMarker.readAsString()).trim();
    }
    // A byte range is valid only against the exact same source URL. When a
    // fallback mirror is selected, discard foreign partial bytes first.
    if (offset > 0 && partialSource != url) {
      await partial.writeAsBytes(<int>[], flush: true);
      offset = 0;
    }
    if (offset == 0) {
      await sourceMarker.writeAsString(url, flush: true);
    }
    final CancelToken cancelToken = CancelToken();
    task.cancelToken = cancelToken;
    task
      ..bytesReceived = offset
      ..totalBytes = 0;
    final Response<ResponseBody> response = await _dio.get<ResponseBody>(
      url,
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.stream,
        headers: offset > 0
            ? <String, String>{'Range': 'bytes=' + offset.toString() + '-'}
            : null,
        followRedirects: true,
      ),
    );
    final int status = response.statusCode ?? 0;
    if (status != 200 && status != 206) {
      throw StateError('HTTP ' + status.toString());
    }
    final bool append = offset > 0 && status == 206;
    if (offset > 0 && !append) {
      offset = 0;
      await partial.writeAsBytes(<int>[], flush: true);
    }
    int? total;
    final String? contentRange = response.headers.value('content-range');
    if (contentRange != null && contentRange.contains('/')) {
      total = int.tryParse(contentRange.split('/').last);
    }
    final int? contentLength = int.tryParse(
      response.headers.value(Headers.contentLengthHeader) ?? '',
    );
    task.totalBytes =
        total ?? (contentLength == null ? 0 : offset + contentLength);
    final RandomAccessFile sink =
        await partial.open(mode: append ? FileMode.append : FileMode.write);
    try {
      await for (final List<int> chunk in response.data!.stream) {
        if (cancelToken.isCancelled || _paused) {
          throw DioException(
            requestOptions: response.requestOptions,
            type: DioExceptionType.cancel,
            message: 'Download paused',
          );
        }
        await sink.writeFrom(chunk);
        task.bytesReceived += chunk.length;
        notifyListeners();
      }
    } finally {
      await sink.close();
    }
    final int savedBytes = await partial.length();
    if (task.totalBytes > 0 && savedBytes < task.totalBytes) {
      throw StateError('Incomplete transfer: ' +
          savedBytes.toString() + '/' + task.totalBytes.toString());
    }
  }

  String _friendlyError(Object? error) {
    final String message = error?.toString() ?? 'Unknown transfer failure';
    if (message.toLowerCase().contains('no space') ||
        message.toLowerCase().contains('disk full') ||
        message.toLowerCase().contains('enospc')) {
      return 'مساحة التخزين غير كافية. احذف ملفات غير ضرورية ثم أعد المحاولة.';
    }
    if (error is DioException) {
      return 'انقطع الاتصال أو تعذر الوصول إلى مصدر الصوت. أعد المحاولة.';
    }
    return 'فشل تنزيل الملف: ' + message;
  }

  void pauseAll() {
    _paused = true;
    for (final QuranDownloadTask task in _tasks.values) {
      if (task.status == QuranDownloadStatus.downloading) {
        task.cancelToken?.cancel('Paused by user');
        task.status = QuranDownloadStatus.paused;
      } else if (task.status == QuranDownloadStatus.queued) {
        task.status = QuranDownloadStatus.paused;
      }
    }
    notifyListeners();
  }

  void resumeAll() {
    _paused = false;
    for (final QuranDownloadTask task in _tasks.values) {
      if (task.status == QuranDownloadStatus.paused &&
          !_running.contains(task.storageKey)) {
        task.status = QuranDownloadStatus.queued;
        if (!_queue.contains(task.storageKey)) _queue.add(task.storageKey);
      }
    }
    notifyListeners();
    _pump();
  }

  void retry(String key) {
    final QuranDownloadTask? task = _tasks[key];
    if (task == null || task.status != QuranDownloadStatus.failed) return;
    task
      ..retryCount = 0
      ..error = null
      ..status = QuranDownloadStatus.queued;
    _queue.insert(0, key);
    notifyListeners();
    _pump();
  }

  void retryFailed({String? reciterId}) {
    for (final QuranDownloadTask task in _tasks.values) {
      if (task.status == QuranDownloadStatus.failed &&
          (reciterId == null || task.reciter.id == reciterId)) {
        task
          ..retryCount = 0
          ..error = null
          ..status = QuranDownloadStatus.queued;
        if (!_queue.contains(task.storageKey)) _queue.add(task.storageKey);
      }
    }
    notifyListeners();
    _pump();
  }

  Future<void> deleteDownload(String key) async {
    await initialize();
    final Map<String, dynamic>? entry = _manifest.remove(key);
    final String? path = entry?['localPath'] as String?;
    if (path != null) {
      final File file = File(path);
      if (await file.exists()) await file.delete();
    }
    final QuranDownloadTask? task = _tasks.remove(key);
    task?.cancelToken?.cancel('Deleted by user');
    _queue.remove(key);
    final File partial = File(p.join(_directory!.path, key + '.part'));
    if (await partial.exists()) await partial.delete();
    final File sourceMarker = File(partial.path + '.source');
    if (await sourceMarker.exists()) await sourceMarker.delete();
    await _saveManifest();
    notifyListeners();
  }

  Future<int> storageFootprintBytes() async {
    await initialize();
    int total = 0;
    // Count verified downloads and resumable .part files so the indicator
    // reflects the actual directory footprint, including interrupted batches.
    await for (final FileSystemEntity entity
        in _directory!.list(followLinks: false)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } on FileSystemException {
          // A concurrent delete/rename should not break the storage summary.
        }
      }
    }
    return total;
  }

  double progressForReciter(QuranReciter reciter) {
    final List<int> surahIds = reciter.surahNumbers.isEmpty
        ? List<int>.generate(114, (int index) => index + 1)
        : reciter.surahNumbers;
    if (surahIds.isEmpty) return 0;

    int knownTotalBytes = 0;
    int knownReceivedBytes = 0;
    bool allSizesKnown = true;
    double completedSurahUnits = 0;

    for (final int surahId in surahIds) {
      final String key = storageKey(reciter.id, surahId);
      final Map<String, dynamic>? saved = _manifest[key];
      if (saved != null && saved['localPath'] != null) {
        final int bytes = (saved['bytes'] as num?)?.toInt() ?? 0;
        if (bytes > 0) {
          knownTotalBytes += bytes;
          knownReceivedBytes += bytes;
        } else {
          allSizesKnown = false;
        }
        completedSurahUnits += 1;
        continue;
      }

      final QuranDownloadTask? task = _tasks[key];
      if (task == null || task.totalBytes <= 0) {
        allSizesKnown = false;
        continue;
      }
      knownTotalBytes += task.totalBytes;
      knownReceivedBytes += task.bytesReceived.clamp(0, task.totalBytes);
      if (task.status == QuranDownloadStatus.completed) {
        completedSurahUnits += 1;
      } else {
        completedSurahUnits += task.progress;
      }
    }

    // Prefer byte-weighting only when every target surah has a known size.
    // Queued items without Content-Length remain in the item-weighted fallback.
    if (allSizesKnown && knownTotalBytes > 0) {
      return (knownReceivedBytes / knownTotalBytes)
          .clamp(0.0, 1.0)
          .toDouble();
    }

    // Include the complete recitation, including files saved in prior sessions
    // and items that are still waiting to start.
    return (completedSurahUnits / surahIds.length)
        .clamp(0.0, 1.0)
        .toDouble();
  }

  Future<List<Map<String, dynamic>>> downloadedForReciter(String reciterId) async {
    await initialize();
    return _manifest.entries
        .where((MapEntry<String, Map<String, dynamic>> entry) =>
            entry.value['reciterId'] == reciterId)
        .map((MapEntry<String, Map<String, dynamic>> entry) =>
            <String, dynamic>{'key': entry.key, ...entry.value})
        .toList(growable: false);
  }
}
