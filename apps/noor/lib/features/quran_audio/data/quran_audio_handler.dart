import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import 'package:awan/features/quran_tafseer/domain/entities/quran_entities.dart';

import 'quran_audio_catalog.dart';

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
    unawaited(_configureAudioSession());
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

  MediaItem? _latestMediaItem;
  PlaybackState _latestPlaybackState = PlaybackState();

  QuranReciter get reciter => _reciter;
  int? get currentSurahNumber =>
      _currentIndex < 0 ? null : _surahs[_currentIndex].id;
  bool get repeatOne => _repeatOne;
  ValueListenable<String?> get errorListenable => _lastError;
  MediaItem? get latestMediaItem => _latestMediaItem;
  PlaybackState get latestPlaybackState => _latestPlaybackState;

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
    if (surahNumber < 1 || surahNumber > _surahs.length) {
      throw RangeError.range(surahNumber, 1, _surahs.length, 'surahNumber');
    }
    await _loadIndex(surahNumber - 1, autoPlay: true);
  }

  /// Reloads the selected surah in the new voice, preserving position and
  /// whether playback was active or paused.
  Future<void> selectReciter(QuranReciter next) async {
    if (_reciter.id == next.id) return;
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
    if (_currentIndex < 0) return;
    if (_currentIndex + 1 < _surahs.length) {
      await _loadIndex(_currentIndex + 1, autoPlay: true);
    } else {
      _publishPlaybackState(processingState: AudioProcessingState.completed);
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
    if (_currentIndex < 0) return;
    if (!_ready) {
      await _loadIndex(_currentIndex, autoPlay: true);
    } else {
      await _player.play();
    }
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    ++_loadToken;
    await _player.stop();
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
    if (_currentIndex + 1 < _surahs.length) {
      await _loadIndex(_currentIndex + 1, autoPlay: true);
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (_currentIndex < 0) return;
    if (_player.position > const Duration(seconds: 3)) {
      await _player.seek(Duration.zero);
    } else if (_currentIndex > 0) {
      await _loadIndex(_currentIndex - 1, autoPlay: true);
    }
  }

  @override
  Future<void> skipToQueueItem(int index) async {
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
      queueIndex: _currentIndex < 0 ? null : _currentIndex,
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
    await _interruptionSubscription?.cancel();
    await _noisySubscription?.cancel();
    await _player.dispose();
    _lastError.dispose();
  }
}
