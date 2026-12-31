import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import 'package:awan/features/quran_tafseer/domain/entities/quran_entities.dart';

import 'quran_audio_catalog.dart';
import 'quran_download_manager.dart';
import 'package:awan/features/religious_audio/data/religious_audio_catalog.dart';

/// Background-capable Quran playback shared with the lock screen, notification,
/// Bluetooth controls and the in-app full/mini players.
class QuranAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  QuranAudioHandler() {
    _player.playbackEventStream.listen(
      (_) => _publishPlaybackState(),
      onError: (Object error, StackTrace stackTrace) {
        _lastError.value = 'Audio state error: ' + error.toString();
      },
    );
    _player.playerStateStream.listen((PlayerState state) {
      _publishPlaybackState();
      if (state.processingState == ProcessingState.completed && !_repeatOne) {
        unawaited(_playNextAfterCompletion());
      }
    });
    _player.errorStream.listen(
      (PlayerException error) {
        _lastError.value = error.message;
      },
      onError: (Object error) {
        _lastError.value = error.toString();
      },
    );
    _player.positionStream.listen((Duration position) {
      if (_activeReligiousTrack == null) return;
      final int bucket = position.inSeconds ~/ 10;
      if (bucket != _lastResumeBucket) {
        _lastResumeBucket = bucket;
        unawaited(_saveReligiousResume());
      }
    });
    unawaited(_configureAudioSession());
    unawaited(_restoreSleepTimer());
  }

  final AudioPlayer _player = AudioPlayer();
  final ValueNotifier<String?> _lastError = ValueNotifier<String?>(null);

  StreamSubscription<AudioInterruptionEvent>? _interruptionSubscription;
  StreamSubscription<void>? _noisySubscription;

  List<Surah> _surahs = const <Surah>[];
  QuranReciter _reciter = QuranReciter.all.first;
  int _currentIndex = -1;
  int _loadToken = 0;
  bool _repeatOne = false;
  bool _ready = false;
  ReligiousAudioTrack? _activeReligiousTrack;
  List<ReligiousAudioTrack> _religiousQueue = const <ReligiousAudioTrack>[];
  int _religiousIndex = -1;
  int _lastResumeBucket = -1;
  Timer? _sleepTimer;
  final ValueNotifier<DateTime?> _sleepTimerEnd = ValueNotifier<DateTime?>(null);
  static const String _sleepTimerPrefsKey = 'quran_audio_sleep_timer_end_ms_v1';
  static const String _resumePrefix = 'religious_audio_resume_v1_';
  static const String _listenedPrefix = 'religious_audio_listened_v1_';

  MediaItem? _latestMediaItem;
  PlaybackState _latestPlaybackState = PlaybackState();

  QuranReciter get reciter => _reciter;
  int? get currentSurahNumber =>
      _currentIndex < 0 ? null : _surahs[_currentIndex].id;
  bool get repeatOne => _repeatOne;
  ValueListenable<String?> get errorListenable => _lastError;
  MediaItem? get latestMediaItem => _latestMediaItem;
  PlaybackState get latestPlaybackState => _latestPlaybackState;
  DateTime? get sleepTimerEnd => _sleepTimerEnd.value;
  ValueListenable<DateTime?> get sleepTimerEndListenable => _sleepTimerEnd;

  Future<void> _restoreSleepTimer() async {
    try {
      final SharedPreferences preferences = await SharedPreferences.getInstance();
      final int? storedEnd = preferences.getInt(_sleepTimerPrefsKey);
      if (storedEnd == null || _sleepTimerEnd.value != null) return;
      final DateTime end = DateTime.fromMillisecondsSinceEpoch(storedEnd);
      final Duration remaining = end.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        await preferences.remove(_sleepTimerPrefsKey);
        return;
      }
      _sleepTimerEnd.value = end;
      _armSleepTimer(remaining);
    } catch (error) {
      debugPrint('Could not restore audio sleep timer: ' + error.toString());
    }
  }

  void _armSleepTimer(Duration remaining) {
    _sleepTimer?.cancel();
    if (remaining <= Duration.zero) {
      unawaited(_finishSleepTimer());
      return;
    }
    _sleepTimer = Timer(remaining, () => unawaited(_finishSleepTimer()));
  }

  Future<void> _finishSleepTimer() async {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    try {
      await pause();
    } catch (error) {
      debugPrint('Sleep timer pause failed: ' + error.toString());
    }
    _sleepTimerEnd.value = null;
    try {
      final SharedPreferences preferences = await SharedPreferences.getInstance();
      await preferences.remove(_sleepTimerPrefsKey);
    } catch (_) {
      // The timer has already stopped playback; persisting its removal is best effort.
    }
  }

  /// Schedules the sleep timer inside the shared audio handler, not the UI
  /// route, so it continues running after the listener leaves the player page.
  Future<void> setSleepTimer(Duration? duration) async {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    if (duration == null || duration <= Duration.zero) {
      _sleepTimerEnd.value = null;
      await preferences.remove(_sleepTimerPrefsKey);
      return;
    }
    final DateTime end = DateTime.now().add(duration);
    _sleepTimerEnd.value = end;
    await preferences.setInt(_sleepTimerPrefsKey, end.millisecondsSinceEpoch);
    _armSleepTimer(duration);
  }

  Future<void> _configureAudioSession() async {
    try {
      final AudioSession session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.speech());
      _noisySubscription =
          session.becomingNoisyEventStream.listen((_) => unawaited(pause()));
      _interruptionSubscription =
          session.interruptionEventStream.listen((AudioInterruptionEvent event) {
        if (event.begin) unawaited(pause());
      });
    } catch (error) {
      debugPrint('Quran audio session setup failed: ' + error.toString());
    }
  }

  /// Installs the existing local 114-surah index; no new database is used.
  Future<void> setCatalog(List<Surah> surahs) async {
    if (surahs.length != 114) {
      throw StateError('The Quran audio catalogue requires all 114 surahs.');
    }
    for (int i = 0; i < surahs.length; i++) {
      if (surahs[i].id != i + 1) {
        throw StateError('Invalid surah index at position ' + (i + 1).toString());
      }
    }
    if (_surahs.isNotEmpty) return;
    _surahs = List<Surah>.unmodifiable(surahs);
    _publishQueue();
  }

  void _publishQueue() {
    // Keep the system/media-session queue aligned with whichever content
    // context is active. Loading Quran metadata must not replace a podcast queue.
    if (_activeReligiousTrack != null) {
      updateQueue(
        _religiousQueue.map(_mediaItemForReligiousTrack).toList(),
      );
      return;
    }
    updateQueue(<MediaItem>[
      for (final Surah surah in _surahs) _mediaItemFor(surah),
    ]);
  }

  MediaItem _mediaItemFor(Surah surah, {Duration? duration}) {
    return MediaItem(
      id: 'quran://' + _reciter.id + '/' + surah.id.toString(),
      album: 'القرآن الكريم',
      title: surah.nameAr,
      artist: _reciter.nameAr,
      duration: duration,
      extras: <String, dynamic>{
        'kind': 'quran',
        'surah': surah.id,
        'reciter': _reciter.id,
      },
    );
  }

  void _setMediaItem(MediaItem? item) {
    _latestMediaItem = item;
    mediaItem.add(item);
  }

  Future<void> playSurah(int surahNumber) async {
    await _saveReligiousResume();
    await _recordReciterListen();
    if (surahNumber < 1 || surahNumber > _surahs.length) {
      throw RangeError.range(surahNumber, 1, _surahs.length, 'surahNumber');
    }
    await _loadIndex(surahNumber - 1, autoPlay: true);
  }

  /// Reloads the selected surah in the new voice, preserving position and
  /// whether playback was active or paused.
  Future<void> _recordReciterListen() async {
    try {
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      final String key = 'quran_reciter_listen_count_' + _reciter.id;
      final int current = preferences.getInt(key) ?? 0;
      await preferences.setInt(key, current + 1);
    } catch (error) {
      debugPrint('Could not save reciter listen count: ' + error.toString());
    }
  }

  Future<void> selectReciter(QuranReciter next) async {
    await _saveReligiousResume();
    if (_reciter.id == next.id) return;
    // A view-level Quran reciter change must not interrupt an independently
    // playing religious podcast/story. Apply the selected voice to the next Quran play.
    if (_activeReligiousTrack != null) {
      _reciter = next;
      return;
    }
    final int previousIndex = _currentIndex;
    final bool wasPlaying = _player.playing;
    final Duration previousPosition = _player.position;
    _reciter = next;
    _publishQueue();
    if (previousIndex >= 0 && previousIndex < _surahs.length) {
      await _loadIndex(
        previousIndex,
        autoPlay: wasPlaying,
        initialPosition: previousPosition,
      );
    }
  }

  Future<void> _loadIndex(
    int index, {
    required bool autoPlay,
    Duration initialPosition = Duration.zero,
  }) async {
    if (index < 0 || index >= _surahs.length) return;

    await _saveReligiousResume();
    _activeReligiousTrack = null;
    _religiousQueue = const <ReligiousAudioTrack>[];
    _religiousIndex = -1;
    _publishQueue();
    final int token = ++_loadToken;
    final Surah surah = _surahs[index];
    _currentIndex = index;
    _ready = false;
    _lastError.value = null;
    _setMediaItem(_mediaItemFor(surah));
    _publishPlaybackState(processingState: AudioProcessingState.loading);

    try {
      await _player.stop();
    } catch (_) {
      // A failed previous network source must not block the alternate source.
    }

    Object? lastFailure;
    final QuranAudioDownloadManager downloads =
        QuranAudioDownloadManager.instance;
    try {
      final String? localPath = await downloads.resolveLocal(_reciter, surah.id);
      if (token != _loadToken) return;
      if (localPath != null) {
        final Duration? duration = await _player.setFilePath(localPath);
        if (token != _loadToken) return;
        _ready = true;
        _setMediaItem(_mediaItemFor(surah, duration: duration));
        if (initialPosition > Duration.zero) {
          final Duration target = duration == null || initialPosition < duration
              ? initialPosition
              : duration;
          await _player.seek(target);
        }
        _publishPlaybackState();
        if (autoPlay) unawaited(_player.play());
        return;
      }
    } catch (error) {
      debugPrint('Local Quran audio lookup failed: ' + error.toString());
    }

    for (final String url in _reciter.audioUrlsForSurah(surah.id)) {
      if (token != _loadToken) return;
      try {
        final Duration? duration = await _player.setUrl(url);
        if (token != _loadToken) return;

        _ready = true;
        _setMediaItem(_mediaItemFor(surah, duration: duration));
        if (initialPosition > Duration.zero) {
          final Duration target = duration == null || initialPosition < duration
              ? initialPosition
              : duration;
          await _player.seek(target);
        }
        _publishPlaybackState();
        unawaited(downloads.enqueueSurah(_reciter, surah.id, priorityHigh: false));
        if (autoPlay) unawaited(_player.play());
        return;
      } catch (error) {
        lastFailure = error;
        debugPrint('Quran source failed (' + url + '): ' + error.toString());
      }
    }

    if (token != _loadToken) return;
    _ready = false;
    _lastError.value = lastFailure == null
        ? 'تعذّر العثور على رابط صالح لهذه السورة.'
        : 'تعذّر تحميل التلاوة. تحقق من الإنترنت ثم أعد المحاولة.';
    _publishPlaybackState(processingState: AudioProcessingState.idle);
  }

  Future<void> _playNextAfterCompletion() async {
    if (_activeReligiousTrack != null) {
      await _markReligiousTrackListened();
      // A finished episode must restart from zero when selected again.
      await _player.seek(Duration.zero);
      await _saveReligiousResume(position: Duration.zero);
      if (_religiousIndex + 1 < _religiousQueue.length) {
        _activeReligiousTrack = null;
        await _loadReligiousTrack(_religiousIndex + 1, autoPlay: true);
      } else {
        _publishPlaybackState(processingState: AudioProcessingState.completed);
      }
      return;
    }
    if (_currentIndex < 0) return;
    if (_currentIndex + 1 < _surahs.length) {
      await _loadIndex(_currentIndex + 1, autoPlay: true);
    } else {
      _publishPlaybackState(processingState: AudioProcessingState.completed);
    }
  }

  Future<void> playReligiousTrack(
    ReligiousAudioTrack track,
    List<ReligiousAudioTrack> filteredQueue,
  ) async {
    await _saveReligiousResume();
    _religiousQueue = List<ReligiousAudioTrack>.unmodifiable(filteredQueue);
    final int index = _religiousQueue.indexWhere(
      (ReligiousAudioTrack item) => item.id == track.id,
    );
    _currentIndex = -1;
    _activeReligiousTrack = track;
    _religiousIndex = index < 0 ? 0 : index;
    updateQueue(_religiousQueue.map(_mediaItemForReligiousTrack).toList());
    await _loadReligiousTrack(_religiousIndex, autoPlay: true);
  }

  AudioDownloadItem _downloadItemForReligiousTrack(
    ReligiousAudioTrack track,
  ) {
    return AudioDownloadItem(
      domain: track.primaryCategory,
      collectionId: track.collectionId,
      itemId: track.id,
      title: track.title,
      creator: track.creator,
      streamUrls: <String>[track.audioUrl],
      category: track.primaryCategory,
      durationMs: track.duration?.inMilliseconds,
      sortOrder: track.episodeNumber ??
          track.publishedAt?.millisecondsSinceEpoch ??
          0,
      publishedAt: track.publishedAt,
    );
  }

  MediaItem _mediaItemForReligiousTrack(
    ReligiousAudioTrack track, {
    Duration? duration,
  }) {
    return MediaItem(
      id: 'religious://' + track.id,
      album: 'الصوتيات الدينية',
      title: track.title,
      artist: track.publisher,
      duration: duration,
      extras: <String, dynamic>{
        'kind': 'religious_audio',
        'trackId': track.id,
        'audioUrl': track.audioUrl,
        'sourceUrl': track.sourceUrl,
        'category': track.categories
            .map((ReligiousAudioCategory value) => value.name)
            .join(','),
      },
    );
  }

  Future<void> _loadReligiousTrack(
    int index, {
    required bool autoPlay,
  }) async {
    if (index < 0 || index >= _religiousQueue.length) return;
    final int token = ++_loadToken;
    final ReligiousAudioTrack track = _religiousQueue[index];
    if (_activeReligiousTrack != null &&
        _activeReligiousTrack!.id != track.id) {
      await _saveReligiousResume();
    }
    _religiousIndex = index;
    _activeReligiousTrack = track;
    _currentIndex = -1;
    _ready = false;
    _lastError.value = null;
    _lastResumeBucket = -1;
    _setMediaItem(_mediaItemForReligiousTrack(track));
    _publishPlaybackState(processingState: AudioProcessingState.loading);
    try {
      await _player.stop();
    } catch (_) {
      // Continue with the selected track despite an earlier source error.
    }
    try {
      final AudioDownloadItem downloadItem =
          _downloadItemForReligiousTrack(track);
      final QuranAudioDownloadManager downloads =
          QuranAudioDownloadManager.instance;
      final String? localPath =
          await downloads.resolveAudioItem(downloadItem);
      if (token != _loadToken) return;
      final Duration? duration = localPath == null
          ? await _player.setUrl(track.audioUrl)
          : await _player.setFilePath(localPath);
      if (token != _loadToken) return;
      if (localPath == null) {
        unawaited(downloads.enqueueAudioItem(
          downloadItem,
          priorityHigh: false,
        ));
      }
      final SharedPreferences preferences = await SharedPreferences.getInstance();
      final int savedMilliseconds =
          preferences.getInt(_resumePrefix + track.id) ?? 0;
      final Duration savedPosition = Duration(milliseconds: savedMilliseconds);
      if (savedPosition > Duration.zero) {
        final Duration target = duration == null || savedPosition < duration
            ? savedPosition
            : duration;
        await _player.seek(target);
      }
      _ready = true;
      _setMediaItem(_mediaItemForReligiousTrack(track, duration: duration));
      _publishPlaybackState();
      if (autoPlay) unawaited(_player.play());
    } catch (error) {
      if (token != _loadToken) return;
      _ready = false;
      _lastError.value = 'تعذّر تحميل الحلقة الصوتية. تحقق من الإنترنت ثم أعد المحاولة.';
      _publishPlaybackState(processingState: AudioProcessingState.idle);
      debugPrint('Religious audio source failed: ' + error.toString());
    }
  }

  Future<void> _markReligiousTrackListened() async {
    final ReligiousAudioTrack? track = _activeReligiousTrack;
    if (track == null) return;
    try {
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      await preferences.setBool(_listenedPrefix + track.id, true);
    } catch (error) {
      debugPrint('Could not save listened state: ' + error.toString());
    }
  }

  Future<void> _saveReligiousResume({Duration? position}) async {
    final ReligiousAudioTrack? track = _activeReligiousTrack;
    if (track == null) return;
    try {
      final SharedPreferences preferences = await SharedPreferences.getInstance();
      await preferences.setInt(
        _resumePrefix + track.id,
        (position ?? _player.position).inMilliseconds,
      );
    } catch (error) {
      debugPrint('Could not persist religious audio position: ' + error.toString());
    }
  }

  Future<void> setRepeatOne(bool enabled) async {
    _repeatOne = enabled;
    await _player.setLoopMode(enabled ? LoopMode.one : LoopMode.off);
    _publishPlaybackState();
  }

  Future<void> setPlaybackSpeed(double speed) async {
    await _player.setSpeed(speed);
    _publishPlaybackState();
  }

  @override
  Future<void> play() async {
    if (_activeReligiousTrack != null) {
      if (!_ready) {
        await _loadReligiousTrack(_religiousIndex, autoPlay: true);
      } else {
        if (_player.processingState == ProcessingState.completed) {
          await _player.seek(Duration.zero);
        }
        await _player.play();
      }
      return;
    }
    if (_currentIndex < 0) return;
    if (!_ready) {
      await _loadIndex(_currentIndex, autoPlay: true);
    } else {
      await _player.play();
    }
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    await _saveReligiousResume();
  }

  @override
  Future<void> stop() async {
    ++_loadToken;
    await _saveReligiousResume();
    await _player.stop();
    _activeReligiousTrack = null;
    _religiousQueue = const <ReligiousAudioTrack>[];
    _religiousIndex = -1;
    _ready = false;
    _currentIndex = -1;
    _setMediaItem(null);
    _publishPlaybackState(processingState: AudioProcessingState.idle);
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() async {
    if (_activeReligiousTrack != null) {
      if (_religiousIndex + 1 < _religiousQueue.length) {
        await _saveReligiousResume();
        await _loadReligiousTrack(_religiousIndex + 1, autoPlay: true);
      }
      return;
    }
    if (_currentIndex + 1 < _surahs.length) {
      await _loadIndex(_currentIndex + 1, autoPlay: true);
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (_activeReligiousTrack != null) {
      if (_player.position > const Duration(seconds: 3)) {
        await _player.seek(Duration.zero);
      } else if (_religiousIndex > 0) {
        await _saveReligiousResume();
        await _loadReligiousTrack(_religiousIndex - 1, autoPlay: true);
      }
      return;
    }
    if (_currentIndex < 0) return;
    if (_player.position > const Duration(seconds: 3)) {
      await _player.seek(Duration.zero);
    } else if (_currentIndex > 0) {
      await _loadIndex(_currentIndex - 1, autoPlay: true);
    }
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (_activeReligiousTrack != null) {
      if (index >= 0 && index < _religiousQueue.length) {
        await _saveReligiousResume();
        await _loadReligiousTrack(index, autoPlay: true);
      }
      return;
    }
    if (index >= 0 && index < _surahs.length) {
      await _loadIndex(index, autoPlay: true);
    }
  }

  @override
  Future<void> fastForward() async {
    final Duration next = _player.position + const Duration(seconds: 15);
    final Duration? duration = _player.duration;
    await _player.seek(duration != null && next > duration ? duration : next);
  }

  @override
  Future<void> rewind() async {
    final Duration next = _player.position - const Duration(seconds: 15);
    await _player.seek(next.isNegative ? Duration.zero : next);
  }

  void _publishPlaybackState({AudioProcessingState? processingState}) {
    final PlaybackState state = PlaybackState(
      controls: <MediaControl>[
        MediaControl.skipToPrevious,
        _player.playing ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
        MediaControl.stop,
      ],
      systemActions: const <MediaAction>{
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const <int>[0, 1, 2],
      processingState:
          processingState ?? _toAudioProcessingState(_player.processingState),
      playing: _player.playing,
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      queueIndex: _activeReligiousTrack != null
          ? _religiousIndex
          : (_currentIndex < 0 ? null : _currentIndex),
      repeatMode: _repeatOne
          ? AudioServiceRepeatMode.one
          : AudioServiceRepeatMode.none,
    );
    _latestPlaybackState = state;
    playbackState.add(state);
  }

  AudioProcessingState _toAudioProcessingState(ProcessingState state) {
    switch (state) {
      case ProcessingState.idle:
        return AudioProcessingState.idle;
      case ProcessingState.loading:
        return AudioProcessingState.loading;
      case ProcessingState.buffering:
        return AudioProcessingState.buffering;
      case ProcessingState.ready:
        return AudioProcessingState.ready;
      case ProcessingState.completed:
        return AudioProcessingState.completed;
    }
  }

  Future<void> dispose() async {
    await _saveReligiousResume();
    await _interruptionSubscription?.cancel();
    await _noisySubscription?.cancel();
    _sleepTimer?.cancel();
    _sleepTimer = null;
    await _player.dispose();
    _lastError.dispose();
    _sleepTimerEnd.dispose();
  }
}
