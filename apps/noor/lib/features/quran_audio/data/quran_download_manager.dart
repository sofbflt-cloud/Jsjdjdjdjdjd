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

/// Normalized audio record for Quran, podcasts, hadith, stories and seerah.
@immutable
class AudioDownloadItem {
  const AudioDownloadItem({
    required this.domain,
    required this.collectionId,
    required this.itemId,
    required this.title,
    required this.creator,
    required this.streamUrls,
    this.category,
    this.durationMs,
    this.sortOrder = 0,
    this.publishedAt,
    this.expectedBytes,
    this.expectedSha256,
  });

  static const Set<String> supportedDomains = <String>{
    'quran',
    'podcasts',
    'hadith',
    'stories',
    'seerah',
  };

  final String domain;
  final String collectionId;
  final String itemId;
  final String title;
  final String creator;
  final List<String> streamUrls;
  final String? category;
  final int? durationMs;
  final int sortOrder;
  final DateTime? publishedAt;
  final int? expectedBytes;
  final String? expectedSha256;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'domain': domain,
        'collectionId': collectionId,
        'itemId': itemId,
        'title': title,
        'creator': creator,
        'streamUrls': streamUrls,
        'category': category,
        'durationMs': durationMs,
        'sortOrder': sortOrder,
        'publishedAt': publishedAt?.toUtc().toIso8601String(),
        'expectedBytes': expectedBytes,
        'expectedSha256': expectedSha256,
      };

  static AudioDownloadItem? fromJson(Map<String, dynamic> json) {
    final dynamic rawUrls = json['streamUrls'];
    final List<String> urls = rawUrls is List
        ? rawUrls
            .map((dynamic value) => value.toString())
            .where((String value) => value.startsWith('https://'))
            .toList(growable: false)
        : <String>[];
    final String domain = (json['domain'] ?? '').toString();
    final String collectionId = (json['collectionId'] ?? '').toString();
    final String itemId = (json['itemId'] ?? '').toString();
    if (!supportedDomains.contains(domain) ||
        collectionId.trim().isEmpty ||
        itemId.trim().isEmpty ||
        urls.isEmpty) {
      return null;
    }
    final String publishedRaw = (json['publishedAt'] ?? '').toString();
    return AudioDownloadItem(
      domain: domain,
      collectionId: collectionId,
      itemId: itemId,
      title: (json['title'] ?? '').toString(),
      creator: (json['creator'] ?? '').toString(),
      streamUrls: urls,
      category: json['category']?.toString(),
      durationMs: (json['durationMs'] as num?)?.toInt(),
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
      publishedAt: publishedRaw.isEmpty ? null : DateTime.tryParse(publishedRaw),
      expectedBytes: (json['expectedBytes'] as num?)?.toInt(),
      expectedSha256: json['expectedSha256']?.toString(),
    );
  }
}

class QuranDownloadTask {
  QuranDownloadTask({
    required this.storageKey,
    required this.priorityHigh,
    this.reciter,
    this.surahId,
    this.audioItem,
    this.status = QuranDownloadStatus.queued,
    this.retryCount = 0,
    this.batchId,
  });

  final String storageKey;
  final bool priorityHigh;
  final QuranReciter? reciter;
  final int? surahId;
  final AudioDownloadItem? audioItem;
  final String? batchId;
  QuranDownloadStatus status;
  int bytesReceived = 0;
  int totalBytes = 0;
  int retryCount = 0;
  String? error;
  CancelToken? cancelToken;

  String get domain => audioItem?.domain ?? 'quran';
  String get collectionId => audioItem?.collectionId ?? reciter!.id;
  String get itemId => audioItem?.itemId ?? surahId.toString();
  String get title => audioItem?.title ?? 'السورة $surahId';
  String get creator => audioItem?.creator ?? reciter?.nameAr ?? '';
  double get progress => totalBytes <= 0
      ? 0
      : (bytesReceived / totalBytes).clamp(0.0, 1.0).toDouble();
}

/// A single manifest and scheduler owns all audio domains. Quran-specific
/// methods remain available for existing player/UI call sites.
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
  final Set<String> _enqueuing = <String>{};
  final Set<String> _userPausedKeys = <String>{};
  final Set<String> _retryWhenStopped = <String>{};
  Map<String, Map<String, dynamic>> _manifest =
      <String, Map<String, dynamic>>{};

  Directory? _directory;
  Future<void>? _initializing;
  bool _initialized = false;
  bool _paused = false;
  bool _storageBlocked = false;
  Future<void> _manifestWrite = Future<void>.value();
  int _activeDownloads = 0;
  String? _globalError;

  Map<String, QuranDownloadTask> get tasks =>
      Map<String, QuranDownloadTask>.unmodifiable(_tasks);
  bool get isPaused => _paused;
  bool get storageBlocked => _storageBlocked;
  String? get globalError => _globalError;
  int get queuedCount => _queue.length;
  int get activeDownloads => _activeDownloads;

  static String storageKey(String reciterId, int surahId) {
    // Preserve the original key so previously downloaded Quran files stay usable.
    return sha256
        .convert(utf8.encode(
            'quran-audio|' + reciterId + '|surah|' + surahId.toString()))
        .toString();
  }

  static String storageKeyFor(
    String domain,
    String collectionId,
    String itemId,
  ) {
    if (!AudioDownloadItem.supportedDomains.contains(domain) ||
        collectionId.trim().isEmpty ||
        itemId.trim().isEmpty) {
      throw ArgumentError('Unsupported audio identity.');
    }
    if (domain == 'quran') {
      final int? surahId = int.tryParse(itemId);
      if (surahId == null) throw ArgumentError.value(itemId, 'itemId');
      if (surahId < 1 || surahId > 114) {
        throw RangeError.range(surahId, 1, 114, 'itemId');
      }
      return storageKey(collectionId, surahId);
    }
    return sha256
        .convert(utf8.encode(
            'audio|' + domain + '|' + collectionId + '|' + itemId))
        .toString();
  }

  Future<void> initialize() {
    if (_initialized) return Future<void>.value();
    return _initializing ??= _doInitialize();
  }

  Future<void> _doInitialize() async {
    try {
      final Directory support = await getApplicationSupportDirectory();
      _directory = Directory(p.join(support.path, 'quran_audio'));
      await _directory!.create(recursive: true);
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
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
      await _restoreInterruptedTasks();
      _initialized = true;
      notifyListeners();
    } finally {
      _initializing = null;
    }
  }

  Future<void> _restoreInterruptedTasks() async {
    bool changed = false;
    bool restoredPausedTasks = false;
    for (final MapEntry<String, Map<String, dynamic>> entry
        in _manifest.entries.toList(growable: false)) {
      final Map<String, dynamic> value = entry.value;
      final String storedStatus = (value['status'] ?? '').toString();
      final bool completed = value['localPath'] != null ||
          storedStatus == QuranDownloadStatus.completed.name;
      if (completed) {
        final String? localPath = value['localPath'] as String?;
        final int expectedBytes = (value['bytes'] as num?)?.toInt() ?? 0;
        final String? expectedHash = value['sha256'] as String?;
        bool validFile = false;
        if (localPath != null &&
            expectedBytes > 0 &&
            expectedHash != null &&
            expectedHash.isNotEmpty) {
          try {
            final File file = File(localPath);
            validFile =
                await file.exists() && await file.length() == expectedBytes;
          } on FileSystemException {
            validFile = false;
          }
        }
        if (!validFile) {
          if (localPath != null) {
            try {
              final File stale = File(localPath);
              if (await stale.exists()) await stale.delete();
            } on FileSystemException {
              // A locked/unreadable stale file is removed from the manifest.
            }
          }
          _manifest.remove(entry.key);
          await _clearPartial(entry.key);
          changed = true;
        }
        continue;
      }

      final Map<String, dynamic> rawItem = value['item'] is Map
          ? Map<String, dynamic>.from(value['item'] as Map)
          : <String, dynamic>{};
      final AudioDownloadItem? item = AudioDownloadItem.fromJson(rawItem);
      final Map<String, dynamic>? rawReciter = value['reciter'] is Map
          ? Map<String, dynamic>.from(value['reciter'] as Map)
          : null;
      final QuranReciter? reciter =
          rawReciter == null ? null : _reciterFromJson(rawReciter);
      final int? surahId = (value['surahId'] as num?)?.toInt();
      if (item == null && (reciter == null || surahId == null)) {
        if (storedStatus == QuranDownloadStatus.downloading.name) {
          value['status'] = QuranDownloadStatus.failed.name;
          value['error'] = 'تعذر استعادة بيانات مهمة التنزيل القديمة.';
          changed = true;
        }
        continue;
      }

      final String partialPath =
          (value['partialPath'] ?? _partialFile(entry.key).path).toString();
      final File partial = File(partialPath);
      final bool partialExists = await partial.exists();
      final QuranDownloadStatus restoredStatus =
          storedStatus == QuranDownloadStatus.failed.name
              ? QuranDownloadStatus.failed
              : QuranDownloadStatus.paused;
      final QuranDownloadTask task = QuranDownloadTask(
        storageKey: entry.key,
        priorityHigh: false,
        reciter: reciter,
        surahId: surahId,
        audioItem: item,
        status: restoredStatus,
        retryCount: (value['retryCount'] as num?)?.toInt() ?? 0,
        batchId: value['batchId']?.toString(),
      );
      task
        ..bytesReceived = partialExists ? await partial.length() : 0
        ..totalBytes = (value['totalBytes'] as num?)?.toInt() ?? 0
        ..error = value['error']?.toString();
      _tasks[entry.key] = task;
      if (restoredStatus == QuranDownloadStatus.paused) {
        restoredPausedTasks = true;
      }
      value
        ..['status'] = restoredStatus.name
        ..['partialPath'] = partial.path;
      changed = true;
    }
    if (changed) await _saveManifest();
    // Surface a Resume action after startup whenever the manifest restored
    // unfinished transfers. No task remains falsely marked as downloading.
    if (restoredPausedTasks) _paused = true;
  }

  QuranReciter _reciterFromJson(Map<String, dynamic> value) {
    final dynamic rawSurahs = value['surahNumbers'];
    final List<int> surahs = rawSurahs is List
        ? rawSurahs
            .map((dynamic id) => int.tryParse(id.toString()) ?? 0)
            .where((int id) => id >= 1 && id <= 114)
            .toList(growable: false)
        : <int>[];
    return QuranReciter(
      id: (value['id'] ?? '').toString(),
      nameAr: (value['nameAr'] ?? '').toString(),
      nameEn: (value['nameEn'] ?? '').toString(),
      folder: (value['folder'] ?? '').toString(),
      riwayah: (value['riwayah'] ?? '').toString(),
      riwayahLabel: (value['riwayahLabel'] ?? '').toString(),
      server: (value['server'] ?? '').toString(),
      surahNumbers: List<int>.unmodifiable(surahs),
    );
  }

  Map<String, dynamic> _reciterToJson(QuranReciter reciter) =>
      <String, dynamic>{
        'id': reciter.id,
        'nameAr': reciter.nameAr,
        'nameEn': reciter.nameEn,
        'folder': reciter.folder,
        'riwayah': reciter.riwayah,
        'riwayahLabel': reciter.riwayahLabel,
        'server': reciter.server,
        'surahNumbers': reciter.surahNumbers,
      };

  Future<void> _saveManifest() {
    final String snapshot = jsonEncode(_manifest);
    _manifestWrite = _manifestWrite.catchError((Object _) {}).then((_) async {
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      await preferences.setString(_manifestKey, snapshot);
    });
    return _manifestWrite;
  }

  File _partialFile(String key) =>
      File(p.join(_directory!.path, key + '.part'));
  File _completedFile(String key) =>
      File(p.join(_directory!.path, key + '.mp3'));
  File _metadataFile(String key) =>
      File(p.join(_directory!.path, key + '.meta'));

  Future<Map<String, dynamic>> _readTransferMetadata(String key) async {
    final File metadata = _metadataFile(key);
    if (!await metadata.exists()) return <String, dynamic>{};
    try {
      final dynamic decoded = jsonDecode(await metadata.readAsString());
      return decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  Future<void> _writeTransferMetadata(
    String key,
    Map<String, dynamic> value,
  ) async {
    await _metadataFile(key).writeAsString(jsonEncode(value), flush: true);
  }

  Future<void> _clearPartial(String key) async {
    for (final File file in <File>[
      _partialFile(key),
      _metadataFile(key),
    ]) {
      if (await file.exists()) await file.delete();
    }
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

  Future<String?> _resolveLocalKey(String key) async {
    await initialize();
    final Map<String, dynamic>? entry = _manifest[key];
    if (entry == null ||
        (entry['status'] != null &&
            entry['status'] != QuranDownloadStatus.completed.name)) {
      return null;
    }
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
      // Corrupt or unreadable files are never passed to the media player.
    }
    await _removeStaleEntry(key, localPath);
    return null;
  }

  Future<String?> resolveLocal(QuranReciter reciter, int surahId) =>
      _resolveLocalKey(storageKey(reciter.id, surahId));

  Future<String?> resolveAudioItem(AudioDownloadItem item) =>
      _resolveLocalKey(
        storageKeyFor(item.domain, item.collectionId, item.itemId),
      );

  Future<void> _persistTask(
    QuranDownloadTask task, {
    String? sourceUrl,
  }) async {
    final Map<String, dynamic> value =
        _manifest[task.storageKey] ?? <String, dynamic>{};
    value.addAll(<String, dynamic>{
      'domain': task.domain,
      'collectionId': task.collectionId,
      'itemId': task.itemId,
      'title': task.title,
      'creator': task.creator,
      'status': task.status.name,
      'partialPath': _partialFile(task.storageKey).path,
      'retryCount': task.retryCount,
      'totalBytes': task.totalBytes,
      'bytesReceived': task.bytesReceived,
      'batchId': task.batchId,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
    });
    if (task.audioItem != null) value['item'] = task.audioItem!.toJson();
    if (task.reciter != null) {
      value['reciter'] = _reciterToJson(task.reciter!);
      value['surahId'] = task.surahId;
      value['reciterId'] = task.reciter!.id;
    }
    if (sourceUrl != null) value['sourceUrl'] = sourceUrl;
    _manifest[task.storageKey] = value;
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
    if (!reciter.supportsSurah(surahId) ||
        reciter.audioUrlsForSurah(surahId).isEmpty) return;
    await initialize();
    final String key = storageKey(reciter.id, surahId);
    if (_enqueuing.contains(key) || _running.contains(key)) return;
    _enqueuing.add(key);
    try {
      if (await resolveLocal(reciter, surahId) != null) return;
      final QuranDownloadTask? existing = _tasks[key];
      if (existing != null) {
        if (existing.status == QuranDownloadStatus.failed ||
            existing.status == QuranDownloadStatus.paused ||
            existing.status == QuranDownloadStatus.queued) {
          _userPausedKeys.remove(key);
          existing
            ..status = QuranDownloadStatus.queued
            ..retryCount = 0
            ..error = null;
          if (!_queue.contains(key)) {
            if (priorityHigh) {
              _queue.insert(0, key);
            } else {
              _queue.add(key);
            }
          }
          await _persistTask(existing);
          notifyListeners();
          _pump();
        }
        return;
      }
      final QuranDownloadTask task = QuranDownloadTask(
        storageKey: key,
        priorityHigh: priorityHigh,
        reciter: reciter,
        surahId: surahId,
      );
      _tasks[key] = task;
      if (priorityHigh) {
        _queue.insert(0, key);
      } else {
        _queue.add(key);
      }
      await _persistTask(task);
      notifyListeners();
      _pump();
    } finally {
      _enqueuing.remove(key);
    }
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

  Future<void> enqueueAudioItem(
    AudioDownloadItem item, {
    bool priorityHigh = true,
    String? batchId,
  }) async {
    if (!AudioDownloadItem.supportedDomains.contains(item.domain) ||
        item.collectionId.trim().isEmpty ||
        item.itemId.trim().isEmpty ||
        item.streamUrls.isEmpty ||
        item.streamUrls.any((String url) => !url.startsWith('https://'))) {
      throw ArgumentError('Audio item requires a supported domain and HTTPS source.');
    }
    await initialize();
    final String key =
        storageKeyFor(item.domain, item.collectionId, item.itemId);
    if (_enqueuing.contains(key) || _running.contains(key)) return;
    _enqueuing.add(key);
    try {
      if (await resolveAudioItem(item) != null) return;
      final QuranDownloadTask? existing = _tasks[key];
      if (existing != null) {
        if (existing.status == QuranDownloadStatus.failed ||
            existing.status == QuranDownloadStatus.paused ||
            existing.status == QuranDownloadStatus.queued) {
          _userPausedKeys.remove(key);
          existing
            ..status = QuranDownloadStatus.queued
            ..retryCount = 0
            ..error = null;
          if (!_queue.contains(key)) {
            if (priorityHigh) {
              _queue.insert(0, key);
            } else {
              _queue.add(key);
            }
          }
          await _persistTask(existing);
          notifyListeners();
          _pump();
        }
        return;
      }
      final QuranDownloadTask task = QuranDownloadTask(
        storageKey: key,
        priorityHigh: priorityHigh,
        audioItem: item,
        batchId: batchId,
      );
      _tasks[key] = task;
      if (priorityHigh) {
        _queue.insert(0, key);
      } else {
        _queue.add(key);
      }
      await _persistTask(task);
      notifyListeners();
      _pump();
    } finally {
      _enqueuing.remove(key);
    }
  }

  Future<void> enqueueAudioCollection(
    List<AudioDownloadItem> items, {
    String? batchId,
  }) async {
    final List<AudioDownloadItem> ordered =
        List<AudioDownloadItem>.of(items)
          ..sort((AudioDownloadItem a, AudioDownloadItem b) {
            final int order = a.sortOrder.compareTo(b.sortOrder);
            if (order != 0) return order;
            return (a.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0))
                .compareTo(
                    b.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0));
          });
    final String id = batchId ??
        sha256
            .convert(utf8.encode(
              'audio-batch|' +
                  ordered
                      .map((AudioDownloadItem item) =>
                          item.domain + ':' + item.collectionId)
                      .join('|') +
                  '|' +
                  DateTime.now().millisecondsSinceEpoch.toString(),
            ))
            .toString();
    for (final AudioDownloadItem item in ordered) {
      await enqueueAudioItem(item, priorityHigh: false, batchId: id);
    }
    _pump();
  }

  void _pump() {
    if (_paused || _storageBlocked || !_initialized) return;
    while (_activeDownloads < concurrencyLimit && _queue.isNotEmpty) {
      final String key = _queue.removeAt(0);
      final QuranDownloadTask? task = _tasks[key];
      if (task == null ||
          _running.contains(key) ||
          task.status == QuranDownloadStatus.completed ||
          task.status == QuranDownloadStatus.failed) {
        continue;
      }
      _running.add(key);
      _activeDownloads++;
      task.status = QuranDownloadStatus.downloading;
      unawaited(_persistTask(task));
      notifyListeners();
      unawaited(_runTask(task).whenComplete(() {
        _activeDownloads--;
        _running.remove(key);
        task.cancelToken = null;
        if (identical(_tasks[key], task) &&
            _retryWhenStopped.remove(key)) {
          _userPausedKeys.remove(key);
          task
            ..retryCount = 0
            ..error = null
            ..status = QuranDownloadStatus.queued;
          if (!_queue.contains(key)) _queue.insert(0, key);
          unawaited(_persistTask(task));
        } else if (identical(_tasks[key], task) &&
            !_paused &&
            !_userPausedKeys.contains(key) &&
            task.status == QuranDownloadStatus.paused &&
            !_queue.contains(key)) {
          task.status = QuranDownloadStatus.queued;
          _queue.insert(0, key);
          unawaited(_persistTask(task));
        }
        _pump();
      }));
    }
  }

  List<String> _urlsForTask(QuranDownloadTask task) {
    if (task.audioItem != null) return task.audioItem!.streamUrls;
    return task.reciter!.audioUrlsForSurah(task.surahId!);
  }

  Map<String, dynamic> _completedManifestEntry(QuranDownloadTask task) =>
      <String, dynamic>{
        'domain': task.domain,
        'collectionId': task.collectionId,
        'itemId': task.itemId,
        'title': task.title,
        'creator': task.creator,
        'status': QuranDownloadStatus.completed.name,
      };

  Future<void> _runTask(QuranDownloadTask task) async {
    final File partial = _partialFile(task.storageKey);
    final File completed = _completedFile(task.storageKey);
    Object? lastFailure;
    final List<String> urls = _urlsForTask(task);

    for (int attempt = task.retryCount; attempt < maxRetries; attempt++) {
      if (_paused ||
          _storageBlocked ||
          _userPausedKeys.contains(task.storageKey)) {
        task.status = QuranDownloadStatus.paused;
        await _persistTask(task);
        return;
      }
      if (attempt > 0) {
        await Future<void>.delayed(Duration(seconds: 1 << (attempt - 1)));
        if (_paused ||
            _storageBlocked ||
            _userPausedKeys.contains(task.storageKey)) {
          task.status = QuranDownloadStatus.paused;
          await _persistTask(task);
          return;
        }
      }

      for (int sourceIndex = 0; sourceIndex < urls.length; sourceIndex++) {
        if (_paused ||
            _storageBlocked ||
            _userPausedKeys.contains(task.storageKey)) {
          task.status = QuranDownloadStatus.paused;
          await _persistTask(task);
          return;
        }
        try {
          await _transfer(task, urls[sourceIndex], partial);
          if (!identical(_tasks[task.storageKey], task)) {
            await _clearPartial(task.storageKey);
            return;
          }
          final int length = await partial.length();
          if (length <= 0) throw StateError('EMPTY_AUDIO_RESPONSE');
          if (task.audioItem?.expectedBytes != null &&
              length != task.audioItem!.expectedBytes) {
            throw StateError('AUDIO_SIZE_MISMATCH');
          }
          final String checksum =
              (await sha256.bind(partial.openRead()).first).toString();
          final String? expectedHash = task.audioItem?.expectedSha256;
          if (expectedHash != null &&
              checksum.toLowerCase() != expectedHash.toLowerCase()) {
            throw StateError('AUDIO_CHECKSUM_MISMATCH');
          }
          if (await completed.exists()) await completed.delete();
          // Partial and final files are on the same volume; rename is atomic.
          final File saved = await partial.rename(completed.path);
          if (!identical(_tasks[task.storageKey], task)) {
            if (await saved.exists()) await saved.delete();
            return;
          }
          final File metadata = _metadataFile(task.storageKey);
          if (await metadata.exists()) await metadata.delete();

          final Map<String, dynamic> entry =
              _completedManifestEntry(task)
                ..addAll(<String, dynamic>{
                  'localPath': saved.path,
                  'bytes': length,
                  'sha256': checksum,
                  'completedAt': DateTime.now().toUtc().toIso8601String(),
                });
          if (task.audioItem != null) entry['item'] = task.audioItem!.toJson();
          if (task.reciter != null) {
            entry['reciterId'] = task.reciter!.id;
            entry['surahId'] = task.surahId;
          }
          _manifest[task.storageKey] = entry;
          task
            ..status = QuranDownloadStatus.completed
            ..bytesReceived = length
            ..totalBytes = length
            ..error = null;
          await _saveManifest();
          notifyListeners();
          return;
        } catch (error) {
          if (!identical(_tasks[task.storageKey], task)) {
            return;
          }
          lastFailure = error;
          if (_paused || (error is DioException && CancelToken.isCancel(error))) {
            task.status = QuranDownloadStatus.paused;
            await _persistTask(task);
            notifyListeners();
            return;
          }
          final String errorText = error.toString().toLowerCase();
          if (errorText.contains('audio_checksum_mismatch') ||
              errorText.contains('audio_size_mismatch') ||
              errorText.contains('incomplete_transfer_')) {
            await _clearPartial(task.storageKey);
            task.bytesReceived = 0;
          }
          if (_isStorageFull(error)) {
            task
              ..status = QuranDownloadStatus.failed
              ..error =
                  'مساحة التخزين غير كافية. أوقفنا بقية التنزيلات لتجنّب تلف الملفات.';
            _storageBlocked = true;
            _globalError = task.error;
            pauseAll();
            await _persistTask(task);
            notifyListeners();
            return;
          }
          // Never append a partial from one mirror to a different mirror.
          if (sourceIndex + 1 < urls.length) {
            await _clearPartial(task.storageKey);
            task.bytesReceived = 0;
          }
        }
      }
      task.retryCount = attempt + 1;
      await _persistTask(task);
    }

    task
      ..status = QuranDownloadStatus.failed
      ..error = _friendlyError(lastFailure);
    await _persistTask(task);
    notifyListeners();
  }

  bool _isStorageFull(Object error) {
    final String message = error.toString().toLowerCase();
    if (error is FileSystemException) {
      final int? code = error.osError?.errorCode;
      if (code == 28 || code == 122) return true;
    }
    return message.contains('enospc') ||
        message.contains('no space left') ||
        message.contains('disk quota') ||
        message.contains('quotaexceeded') ||
        message.contains('storage full');
  }

  Future<void> _transfer(
    QuranDownloadTask task,
    String url,
    File partial,
  ) async {
    final String key = task.storageKey;
    Map<String, dynamic> metadata = await _readTransferMetadata(key);
    int offset = await partial.exists() ? await partial.length() : 0;
    final String savedUrl = (metadata['url'] ?? '').toString();
    final String etag = (metadata['etag'] ?? '').toString();
    final String lastModified = (metadata['lastModified'] ?? '').toString();
    final bool hasValidator = etag.isNotEmpty || lastModified.isNotEmpty;
    bool canResume = offset > 0 && savedUrl == url && hasValidator;

    if (offset > 0 && !canResume) {
      await _clearPartial(key);
      offset = 0;
      metadata = <String, dynamic>{};
    }

    final CancelToken cancelToken = CancelToken();
    task.cancelToken = cancelToken;
    task
      ..bytesReceived = offset
      ..totalBytes = 0;

    Response<ResponseBody> response = await _dio.get<ResponseBody>(
      url,
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.stream,
        headers: canResume
            ? <String, String>{
                'Range': 'bytes=' + offset.toString() + '-',
                'If-Range': etag.isNotEmpty ? etag : lastModified,
              }
            : null,
        followRedirects: true,
        validateStatus: (int? status) =>
            status != null && (status < 500 || status == 416),
      ),
    );

    int status = response.statusCode ?? 0;
    if (status == 416 && offset > 0) {
      await _clearPartial(key);
      offset = 0;
      canResume = false;
      response = await _dio.get<ResponseBody>(
        url,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: true,
          validateStatus: (int? value) => value != null && value < 500,
        ),
      );
      status = response.statusCode ?? 0;
    }
    if (status == 403 || status == 404 || status == 410) {
      throw StateError('SOURCE_REJECTED_' + status.toString());
    }
    if (status != 200 && status != 206) {
      throw StateError('HTTP_SOURCE_' + status.toString());
    }

    String? contentRange = response.headers.value('content-range');
    bool append = canResume && status == 206;

    if (!canResume && status == 206) {
      final RegExpMatch? initialRange = contentRange == null
          ? null
          : RegExp(r'^bytes\s+(\d+)-(\d+)/(\d+|\*)$')
              .firstMatch(contentRange.trim());
      final int? initialStart =
          initialRange == null ? null : int.tryParse(initialRange.group(1)!);
      if (initialStart != 0) {
        await _clearPartial(key);
        throw StateError('UNEXPECTED_PARTIAL_CONTENT');
      }
    }

    final String? responseEtag = response.headers.value('etag');
    final String? responseLastModified =
        response.headers.value('last-modified');

    if (append) {
      final RegExpMatch? rangeMatch = contentRange == null
          ? null
          : RegExp(r'^bytes\s+(\d+)-(\d+)/(\d+|\*)$')
              .firstMatch(contentRange.trim());
      final int? rangeStart =
          rangeMatch == null ? null : int.tryParse(rangeMatch.group(1)!);
      final bool validatorChanged =
          (etag.isNotEmpty &&
              responseEtag != null &&
              responseEtag != etag) ||
          (lastModified.isNotEmpty &&
              responseLastModified != null &&
              responseLastModified != lastModified);
      if (rangeStart != offset || validatorChanged) {
        await _clearPartial(key);
        offset = 0;
        append = false;
        response = await _dio.get<ResponseBody>(
          url,
          cancelToken: cancelToken,
          options: Options(
            responseType: ResponseType.stream,
            followRedirects: true,
            validateStatus: (int? value) => value != null && value < 500,
          ),
        );
        status = response.statusCode ?? 0;
        if (status == 403 || status == 404 || status == 410) {
          throw StateError('SOURCE_REJECTED_' + status.toString());
        }
        if (status != 200) {
          throw StateError('HTTP_SOURCE_' + status.toString());
        }
        contentRange = response.headers.value('content-range');
      }
    } else if (offset > 0) {
      // The server ignored Range and returned a fresh complete response.
      offset = 0;
      await partial.writeAsBytes(<int>[], flush: true);
    }

    final String actualEtag =
        response.headers.value('etag') ?? (append ? etag : '');
    final String actualLastModified =
        response.headers.value('last-modified') ??
            (append ? lastModified : '');
    await _writeTransferMetadata(key, <String, dynamic>{
      'url': url,
      'etag': actualEtag,
      'lastModified': actualLastModified,
    });

    int? total;
    final String? actualContentRange =
        response.headers.value('content-range');
    if (actualContentRange != null && actualContentRange.contains('/')) {
      final String rawTotal = actualContentRange.split('/').last;
      total = int.tryParse(rawTotal);
    }
    final int? contentLength = int.tryParse(
      response.headers.value(Headers.contentLengthHeader) ?? '',
    );
    task.totalBytes =
        total ?? (contentLength == null ? 0 : offset + contentLength);

    final RandomAccessFile sink = await partial.open(
      mode: append ? FileMode.append : FileMode.write,
    );
    try {
      await for (final List<int> chunk in response.data!.stream) {
        if (cancelToken.isCancelled ||
            _paused ||
            _storageBlocked ||
            _userPausedKeys.contains(key)) {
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
    if (task.totalBytes > 0 && savedBytes != task.totalBytes) {
      throw StateError('INCOMPLETE_TRANSFER_' +
          savedBytes.toString() + '/' + task.totalBytes.toString());
    }
  }

  String _friendlyError(Object? error) {
    final String message = error?.toString() ?? 'Unknown transfer failure';
    final String lower = message.toLowerCase();
    if (error != null && _isStorageFull(error)) {
      return 'مساحة التخزين غير كافية. حرّر مساحة ثم اضغط إعادة المحاولة.';
    }
    if (lower.contains('source_rejected_403')) {
      return 'رفض مصدر الصوت طلب التنزيل (403). جرّب إعادة المحاولة لاحقاً.';
    }
    if (lower.contains('source_rejected_404') ||
        lower.contains('source_rejected_410')) {
      return 'مصدر هذه المادة لم يعد متاحاً (404/410).';
    }
    if (lower.contains('416')) {
      return 'رفض الخادم نقطة الاستئناف (416). أُعيد ضبط الجزء؛ أعد المحاولة.';
    }
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        return 'انتهت مهلة الاتصال أثناء التنزيل. أعد المحاولة.';
      }
      return 'انقطع الاتصال بالشبكة أثناء التنزيل. أعد المحاولة.';
    }
    if (lower.contains('checksum') || lower.contains('size_mismatch')) {
      return 'فشل التحقق من سلامة الملف. أُزيل الملف غير السليم؛ أعد المحاولة.';
    }
    return 'تعذر تنزيل الملف: ' + message;
  }

  /// Resumes one paused transfer without affecting other reciters/categories.
  /// If its cancelled worker is still releasing the per-item lock, the
  /// completion callback re-queues it after that lock is released.
  void resumeDownload(String key) {
    final QuranDownloadTask? task = _tasks[key];
    if (task == null || task.status != QuranDownloadStatus.paused) return;
    if (_paused || _storageBlocked) return;

    _userPausedKeys.remove(key);
    if (_running.contains(key)) {
      notifyListeners();
      return;
    }
    task
      ..error = null
      ..status = QuranDownloadStatus.queued;
    if (!_queue.contains(key)) _queue.insert(0, key);
    unawaited(_persistTask(task));
    notifyListeners();
    _pump();
  }

  /// Pauses one transfer without pausing unrelated categories or readers.
  /// The per-key lock prevents the active worker from silently re-queueing it.
  void pauseDownload(String key) {
    final QuranDownloadTask? task = _tasks[key];
    if (task == null ||
        task.status == QuranDownloadStatus.completed ||
        task.status == QuranDownloadStatus.failed ||
        task.status == QuranDownloadStatus.paused) {
      return;
    }
    _userPausedKeys.add(key);
    _queue.remove(key);
    if (task.status == QuranDownloadStatus.downloading) {
      task.cancelToken?.cancel('Paused by user');
    }
    task.status = QuranDownloadStatus.paused;
    unawaited(_persistTask(task));
    notifyListeners();
  }

  /// Pauses active and queued work in one audio domain only.
  void pauseDomain(String domain) {
    final List<String> keys = _tasks.values
        .where((QuranDownloadTask task) =>
            task.domain == domain &&
            (task.status == QuranDownloadStatus.downloading ||
                task.status == QuranDownloadStatus.queued))
        .map((QuranDownloadTask task) => task.storageKey)
        .toList(growable: false);
    for (final String key in keys) {
      pauseDownload(key);
    }
  }

  /// True only when the domain has pending work and every pending item is paused.
  bool isDomainPaused(String domain) {
    final List<QuranDownloadTask> pending = _tasks.values
        .where((QuranDownloadTask task) =>
            task.domain == domain &&
            (task.status == QuranDownloadStatus.downloading ||
                task.status == QuranDownloadStatus.queued ||
                task.status == QuranDownloadStatus.paused))
        .toList(growable: false);
    return pending.isNotEmpty &&
        pending.every((QuranDownloadTask task) =>
            task.status == QuranDownloadStatus.paused);
  }

  /// Resumes only paused work in the requested domain.
  void resumeDomain(String domain) {
    if (_paused || _storageBlocked) return;
    for (final QuranDownloadTask task in _tasks.values) {
      if (task.domain != domain ||
          task.status != QuranDownloadStatus.paused) {
        continue;
      }
      _userPausedKeys.remove(task.storageKey);
      // An active worker is still unwinding its cancellation. Its completion
      // callback will enqueue the task once it releases the key lock.
      if (_running.contains(task.storageKey)) continue;
      task.status = QuranDownloadStatus.queued;
      if (!_queue.contains(task.storageKey)) {
        _queue.add(task.storageKey);
      }
      unawaited(_persistTask(task));
    }
    notifyListeners();
    _pump();
  }

  void pauseAll() {
    _paused = true;
    for (final QuranDownloadTask task in _tasks.values) {
      if (task.status == QuranDownloadStatus.downloading) {
        task.cancelToken?.cancel('Paused by user');
        task.status = QuranDownloadStatus.paused;
        unawaited(_persistTask(task));
      } else if (task.status == QuranDownloadStatus.queued) {
        task.status = QuranDownloadStatus.paused;
        unawaited(_persistTask(task));
      }
    }
    notifyListeners();
  }

  void resumeAll() {
    _userPausedKeys.clear();
    _paused = false;
    _storageBlocked = false;
    _globalError = null;
    for (final QuranDownloadTask task in _tasks.values) {
      if (task.status == QuranDownloadStatus.paused &&
          !_running.contains(task.storageKey)) {
        task.status = QuranDownloadStatus.queued;
        if (!_queue.contains(task.storageKey)) {
          _queue.add(task.storageKey);
        }
        unawaited(_persistTask(task));
      }
    }
    notifyListeners();
    _pump();
  }

  void retry(String key) {
    final QuranDownloadTask? task = _tasks[key];
    if (task == null || task.status != QuranDownloadStatus.failed) return;
    _storageBlocked = false;
    _paused = false;
    _globalError = null;
    _userPausedKeys.remove(key);
    task
      ..retryCount = 0
      ..error = null;
    if (_running.contains(key)) {
      _retryWhenStopped.add(key);
      notifyListeners();
      return;
    }
    task.status = QuranDownloadStatus.queued;
    if (!_queue.contains(key)) _queue.insert(0, key);
    unawaited(_persistTask(task));
    notifyListeners();
    _pump();
  }

  void retryFailed({
    String? reciterId,
    String? domain,
    String? collectionId,
  }) {
    final bool recoveringFromStorage = _storageBlocked;
    _storageBlocked = false;
    if (recoveringFromStorage) _paused = false;
    _globalError = null;
    for (final QuranDownloadTask task in _tasks.values) {
      if (task.status == QuranDownloadStatus.failed &&
          (reciterId == null || task.reciter?.id == reciterId) &&
          (domain == null || task.domain == domain) &&
          (collectionId == null || task.collectionId == collectionId)) {
        _userPausedKeys.remove(task.storageKey);
        task
          ..retryCount = 0
          ..error = null;
        if (_running.contains(task.storageKey)) {
          _retryWhenStopped.add(task.storageKey);
        } else {
          task.status = QuranDownloadStatus.queued;
          if (!_queue.contains(task.storageKey)) {
            _queue.add(task.storageKey);
          }
          unawaited(_persistTask(task));
        }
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
    _userPausedKeys.remove(key);
    task?.cancelToken?.cancel('Deleted by user');
    _retryWhenStopped.remove(key);
    _queue.remove(key);
    await _clearPartial(key);
    await _saveManifest();
    notifyListeners();
  }

  Future<int> storageFootprintBytes({String? domain}) async {
    await initialize();
    final Set<String> paths = <String>{};
    for (final MapEntry<String, Map<String, dynamic>> entry
        in _manifest.entries) {
      if (domain != null &&
          (entry.value['domain'] ?? 'quran') != domain) continue;
      final String? localPath = entry.value['localPath'] as String?;
      final String? partialPath = entry.value['partialPath'] as String?;
      if (localPath != null) paths.add(localPath);
      if (partialPath != null) paths.add(partialPath);
      if (partialPath != null) {
        paths.add(_metadataFile(entry.key).path);
      }
    }
    if (domain == null) {
      await for (final FileSystemEntity entity
          in _directory!.list(followLinks: false)) {
        if (entity is File &&
            (entity.path.endsWith('.part') ||
                entity.path.endsWith('.mp3') ||
                entity.path.endsWith('.meta'))) {
          paths.add(entity.path);
        }
      }
    }
    int total = 0;
    for (final String path in paths) {
      try {
        final File file = File(path);
        if (await file.exists()) total += await file.length();
      } on FileSystemException {
        // A concurrent rename/delete must not break the storage summary.
      }
    }
    return total;
  }

  bool _hasCompletedFileSync(Map<String, dynamic>? entry) {
    if (entry == null ||
        entry['status'] != QuranDownloadStatus.completed.name) {
      return false;
    }
    final String? path = entry['localPath'] as String?;
    final int expectedBytes = (entry['bytes'] as num?)?.toInt() ?? 0;
    final String? expectedHash = entry['sha256'] as String?;
    if (path == null || expectedBytes <= 0 ||
        expectedHash == null || expectedHash.isEmpty) {
      return false;
    }
    try {
      final File file = File(path);
      return file.existsSync() && file.lengthSync() == expectedBytes;
    } on FileSystemException {
      return false;
    }
  }

  int downloadedCountForReciter(QuranReciter reciter) {
    final List<int> ids = reciter.surahNumbers.isEmpty
        ? List<int>.generate(114, (int index) => index + 1)
        : reciter.surahNumbers;
    return ids.where((int id) =>
        _hasCompletedFileSync(_manifest[storageKey(reciter.id, id)])).length;
  }

  int availableCountForReciter(QuranReciter reciter) =>
      reciter.surahNumbers.isEmpty ? 114 : reciter.surahNumbers.length;

  String downloadStateForReciter(QuranReciter reciter) {
    final int total = availableCountForReciter(reciter);
    final int complete = downloadedCountForReciter(reciter);
    if (total > 0 && complete >= total) return 'completed';
    if (complete > 0) return 'partial';
    final bool activeOrResumable = _tasks.values.any(
      (QuranDownloadTask task) =>
          task.reciter?.id == reciter.id &&
          (task.status == QuranDownloadStatus.queued ||
              task.status == QuranDownloadStatus.downloading ||
              task.status == QuranDownloadStatus.paused ||
              task.status == QuranDownloadStatus.failed &&
                  task.bytesReceived > 0),
    );
    return activeOrResumable ? 'partial' : 'none';
  }

  double progressForReciter(QuranReciter reciter) {
    final List<int> ids = reciter.surahNumbers.isEmpty
        ? List<int>.generate(114, (int index) => index + 1)
        : reciter.surahNumbers;
    if (ids.isEmpty) return 0;
    double completedUnits = 0;
    for (final int id in ids) {
      final String key = storageKey(reciter.id, id);
      final Map<String, dynamic>? saved = _manifest[key];
      if (_hasCompletedFileSync(saved)) {
        completedUnits += 1;
        continue;
      }
      final QuranDownloadTask? task = _tasks[key];
      if (task != null) {
        if (task.status == QuranDownloadStatus.completed) {
          completedUnits += 1;
        } else if (task.totalBytes > 0) {
          completedUnits += task.progress;
        }
      }
    }
    return (completedUnits / ids.length).clamp(0.0, 1.0).toDouble();
  }

  int downloadedCountForCollection(String domain, String collectionId) {
    return _manifest.values.where((Map<String, dynamic> entry) =>
        (entry['domain'] ?? 'quran') == domain &&
        entry['collectionId'] == collectionId &&
        _hasCompletedFileSync(entry)).length;
  }

  int queuedCountForCollection(String domain, String collectionId) =>
      _tasks.values.where((QuranDownloadTask task) =>
          task.domain == domain &&
          task.collectionId == collectionId &&
          (task.status == QuranDownloadStatus.queued ||
              task.status == QuranDownloadStatus.downloading ||
              task.status == QuranDownloadStatus.paused)).length;

  double progressForCollection(
    String domain,
    String collectionId,
    int totalItems,
  ) {
    if (totalItems <= 0) return 0;
    final Map<String, double> progress = <String, double>{};
    for (final MapEntry<String, Map<String, dynamic>> entry
        in _manifest.entries) {
      final Map<String, dynamic> value = entry.value;
      if ((value['domain'] ?? 'quran') == domain &&
          value['collectionId'] == collectionId &&
          _hasCompletedFileSync(value)) {
        progress[value['itemId'].toString()] = 1;
      }
    }
    for (final QuranDownloadTask task in _tasks.values) {
      if (task.domain == domain &&
          task.collectionId == collectionId &&
          !progress.containsKey(task.itemId)) {
        progress[task.itemId] = task.status == QuranDownloadStatus.completed
            ? 1
            : task.progress;
      }
    }
    final double completed = progress.values.fold<double>(
        0, (double sum, double value) => sum + value);
    return (completed / totalItems).clamp(0.0, 1.0).toDouble();
  }

  bool isAudioItemDownloaded(AudioDownloadItem item) =>
      _hasCompletedFileSync(
        _manifest[storageKeyFor(item.domain, item.collectionId, item.itemId)],
      );

  Future<List<Map<String, dynamic>>> downloadedAudioItems({
    String? domain,
    String? collectionId,
  }) async {
    await initialize();
    return _manifest.entries
        .where((MapEntry<String, Map<String, dynamic>> entry) {
          final Map<String, dynamic> value = entry.value;
          return _hasCompletedFileSync(value) &&
              (domain == null || value['domain'] == domain) &&
              (collectionId == null || value['collectionId'] == collectionId);
        })
        .map((MapEntry<String, Map<String, dynamic>> entry) =>
            <String, dynamic>{'key': entry.key, ...entry.value})
        .toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> downloadedForReciter(
      String reciterId) async {
    await initialize();
    return _manifest.entries
        .where((MapEntry<String, Map<String, dynamic>> entry) =>
            (entry.value['reciterId'] == reciterId ||
                entry.value['collectionId'] == reciterId) &&
            _hasCompletedFileSync(entry.value))
        .map((MapEntry<String, Map<String, dynamic>> entry) =>
            <String, dynamic>{'key': entry.key, ...entry.value})
        .toList(growable: false);
  }
}
