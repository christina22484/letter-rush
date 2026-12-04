import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_logger.dart';
import '../security/secure_preferences.dart';

/// Sound effect identifiers bundled under `assets/audio/`.
enum GameSfx {
  countdownTick('audio/tick.wav'),
  roundReveal('audio/reveal.wav'),
  finishLock('audio/finish.wav'),
  roundWin('audio/win.wav');

  const GameSfx(this.assetPath);
  final String assetPath;
}

/// Provides optional haptic feedback and sound cues respecting user settings.
class FeedbackService {
  FeedbackService(this._ref);

  final Ref _ref;
  AudioPlayer? _player;

  Future<void> triggerImpact({bool heavy = false}) async {
    final prefs = _ref.read(preferencesProvider);
    if (!prefs.hapticsEnabled) {
      return;
    }
    try {
      if (heavy) {
        await HapticFeedback.heavyImpact();
      } else {
        await HapticFeedback.mediumImpact();
      }
    } catch (_) {
      // Ignored on platforms/tests without haptic hardware.
    }
  }

  Future<void> playSfx(GameSfx sfx) async {
    final prefs = _ref.read(preferencesProvider);
    if (!prefs.soundEnabled) {
      return;
    }
    try {
      _player ??= AudioPlayer();
      await _player!.play(AssetSource(sfx.assetPath), volume: 0.65);
    } catch (error) {
      // Gracefully no-op if audio asset or plugin is unavailable (e.g. tests).
      AppLogger.debug('FeedbackService', 'SFX playback skipped');
    }
  }

  void dispose() {
    _player?.dispose();
    _player = null;
  }
}

final feedbackServiceProvider = Provider<FeedbackService>((ref) {
  final service = FeedbackService(ref);
  ref.onDispose(service.dispose);
  return service;
});
