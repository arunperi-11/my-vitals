import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';

/// Makes the recorder and player. Tests put their own in place.
VoiceRecorder Function() newVoiceRecorder = _MicrophoneRecorder.new;
VoicePlayer Function() newVoicePlayer = _SpeakerPlayer.new;

abstract interface class VoiceRecorder {
  /// Asks to use the microphone if that hasn't been answered yet.
  Future<bool> isAllowed();

  Future<void> start(String path);

  /// Whether it is recording now. A phone call, for example, pauses it.
  Stream<bool> get recording;

  Future<void> pause();
  Future<void> resume();

  /// Finishes the file.
  Future<void> stop();

  /// Stops and removes the file.
  Future<void> cancel();
  Future<void> dispose();
}

abstract interface class VoicePlayer {
  Future<void> play(String path);
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> seek(Duration position);
  Stream<Duration> get position;
  Stream<void> get finished;
  Future<void> dispose();
}

class _MicrophoneRecorder implements VoiceRecorder {
  final _recorder = AudioRecorder();

  @override
  Future<bool> isAllowed() => _recorder.hasPermission();

  @override
  Future<void> start(String path) => _recorder.start(
    // Plenty for speech, at about half a megabyte a minute.
    const RecordConfig(
      bitRate: 64000,
      numChannels: 1,
      audioInterruption: AudioInterruptionMode.pauseResume,
    ),
    path: path,
  );

  @override
  Stream<bool> get recording =>
      _recorder.onStateChanged().map((state) => state == RecordState.record);

  @override
  Future<void> pause() => _recorder.pause();

  @override
  Future<void> resume() => _recorder.resume();

  @override
  Future<void> stop() => _recorder.stop();

  @override
  Future<void> cancel() => _recorder.cancel();

  @override
  Future<void> dispose() => _recorder.dispose();
}

class _SpeakerPlayer implements VoicePlayer {
  final _player = AudioPlayer();

  @override
  Future<void> play(String path) async {
    // Recording leaves iOS set up for the microphone. This sets it back, and
    // is heard even when the phone is on silent.
    await AudioPlayer.global.setAudioContext(AudioContextConfig().build());
    await _player.play(DeviceFileSource(path));
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> resume() => _player.resume();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Stream<Duration> get position => _player.onPositionChanged;

  @override
  Stream<void> get finished => _player.onPlayerComplete;

  @override
  Future<void> dispose() => _player.dispose();
}

/// 1:05, or 1:02:05 from an hour.
String formatLength(Duration length) {
  String two(int n) => n.toString().padLeft(2, '0');
  final minutes = length.inMinutes % 60;
  final seconds = two(length.inSeconds % 60);
  return length.inHours > 0
      ? '${length.inHours}:${two(minutes)}:$seconds'
      : '$minutes:$seconds';
}
