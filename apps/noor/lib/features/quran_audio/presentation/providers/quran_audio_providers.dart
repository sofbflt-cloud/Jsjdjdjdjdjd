import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:awan/features/quran_audio/data/quran_audio_handler.dart';
import 'package:awan/features/quran_audio/data/quran_download_manager.dart';

/// Created only when the Quran audio screen is first opened.
final FutureProvider<QuranAudioHandler> quranAudioHandlerProvider =
    FutureProvider<QuranAudioHandler>((Ref ref) async {
  final AudioHandler handler = await AudioService.init(
    builder: QuranAudioHandler.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.saip.awan.quran.audio',
      androidNotificationChannelName: 'القرآن الكريم',
      androidNotificationOngoing: true,
    ),
  );
  if (handler is! QuranAudioHandler) {
    throw StateError('Quran audio handler was not initialised correctly.');
  }
  ref.onDispose(() => unawaited(handler.dispose()));
  return handler;
});

/// Mini-player visibility is passive; it never starts the audio service itself.
final StateProvider<QuranAudioHandler?> activeQuranAudioHandlerProvider =
    StateProvider<QuranAudioHandler?>((Ref ref) => null);

/// Persistent download scheduler, independent from reciter and playback state.
final ChangeNotifierProvider<QuranAudioDownloadManager> quranDownloadManagerProvider =
    ChangeNotifierProvider<QuranAudioDownloadManager>((Ref ref) {
  final QuranAudioDownloadManager manager = QuranAudioDownloadManager.instance;
  unawaited(manager.initialize());
  return manager;
});
