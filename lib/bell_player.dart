// lib/bell_player.dart

import 'package:audioplayers/audioplayers.dart';

class BellPlayer {
  static final AudioPlayer _player = AudioPlayer();

  /// Call this when a “bell” packet arrives.
  static Future<void> playBell() async {
    try {
      // Loop the sound indefinitely until stopped.
      await _player.setReleaseMode(ReleaseMode.loop);
      await _player.play(AssetSource('sounds/bell.mp3'));
    } catch (e) {
      // (You can log this if you like.)
    }
  }

  /// Call this when the user taps “Acknowledge Bell.”
  static Future<void> stopBell() async {
    try {
      await _player.stop();
    } catch (e) {
      // (You can log this if you like.)
    }
  }
}
