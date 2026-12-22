import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../family/form_parts.dart';
import '../theme/app_colors.dart';
import 'voice.dart';

/// Records a voice message, starting at once, and hands the file to [onSave].
/// It closes only with its buttons, so a message isn't lost by a stray tap.
Future<void> showRecordVoiceSheet(
  BuildContext context, {
  required Future<void> Function(String path, Duration length) onSave,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  isDismissible: false,
  enableDrag: false,
  backgroundColor: AppColors.mist,
  builder: (_) =>
      PopScope(canPop: false, child: _RecordVoiceSheet(onSave: onSave)),
);

enum _Stage { starting, recording, stopped, denied, failed }

class _RecordVoiceSheet extends StatefulWidget {
  const _RecordVoiceSheet({required this.onSave});

  final Future<void> Function(String path, Duration length) onSave;

  @override
  State<_RecordVoiceSheet> createState() => _RecordVoiceSheetState();
}

class _RecordVoiceSheetState extends State<_RecordVoiceSheet> {
  final _recorder = newVoiceRecorder();
  final _path = p.join(
    Directory.systemTemp.path,
    'voice-${DateTime.now().microsecondsSinceEpoch}.m4a',
  );

  /// Runs only while recording, so pauses aren't counted.
  final _clock = Stopwatch();
  late final Timer _tick;
  StreamSubscription<bool>? _states;
  var _stage = _Stage.starting;
  bool _busy = false;
  bool _saveFailed = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_clock.isRunning) setState(() {});
    });
    unawaited(_start());
  }

  @override
  void dispose() {
    _tick.cancel();
    unawaited(_states?.cancel());
    unawaited(_recorder.dispose());
    super.dispose();
  }

  Future<void> _start() async {
    try {
      if (!await _recorder.isAllowed()) {
        if (mounted) setState(() => _stage = _Stage.denied);
        return;
      }
      if (!mounted) return;
      _states = _recorder.recording.listen((recording) {
        if (!mounted) return;
        setState(() => recording ? _clock.start() : _clock.stop());
      });
      await _recorder.start(_path);
      if (mounted) setState(() => _stage = _Stage.recording);
    } catch (error, stack) {
      _report(error, stack);
      if (mounted) setState(() => _stage = _Stage.failed);
    }
  }

  void _report(Object error, StackTrace stack) => FlutterError.reportError(
    FlutterErrorDetails(exception: error, stack: stack),
  );

  Future<void> _pauseOrResume() async {
    try {
      await (_clock.isRunning ? _recorder.pause() : _recorder.resume());
    } catch (error, stack) {
      _report(error, stack);
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _saveFailed = false;
    });
    try {
      // A second try has already stopped, and only needs to save.
      if (_stage == _Stage.recording) {
        await _recorder.stop();
        _clock.stop();
        _stage = _Stage.stopped;
      }
      await widget.onSave(_path, _clock.elapsed);
    } catch (error, stack) {
      _report(error, stack);
      if (mounted) {
        setState(() {
          _busy = false;
          _saveFailed = true;
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _cancel() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (_stage == _Stage.recording) await _recorder.cancel();
      if (_stage == _Stage.stopped) await File(_path).delete();
    } catch (error, stack) {
      _report(error, stack);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final problem = switch (_stage) {
      _Stage.denied =>
        'To record a voice message, allow the microphone for SwasthyaOne in '
            'Settings.',
      _Stage.failed => "Couldn't start recording. Please try again.",
      _ => null,
    };
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: const Text(
                'Voice message',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 16),
            if (problem != null)
              Text(problem, style: const TextStyle(fontSize: 15))
            else
              _buildRecording(),
            if (_saveFailed)
              const ErrorText("Couldn't save. Please try again."),
            const SizedBox(height: 20),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              overflowAlignment: OverflowBarAlignment.end,
              spacing: 8,
              overflowSpacing: 8,
              children: [
                TextButton(
                  onPressed: _busy || _stage == _Stage.starting
                      ? null
                      : _cancel,
                  child: Text(problem == null ? 'Discard' : 'Close'),
                ),
                if (problem == null)
                  FilledButton.icon(
                    onPressed: _busy || _stage == _Stage.starting
                        ? null
                        : _save,
                    icon: const Icon(Icons.stop_rounded, size: 20),
                    label: const Text('Stop and save'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecording() {
    final running = _clock.isRunning;
    final status = switch (_stage) {
      _Stage.starting => 'Starting…',
      _Stage.stopped => 'Recorded',
      _ => running ? 'Recording' : 'Paused',
    };
    return Row(
      children: [
        Icon(
          Icons.fiber_manual_record_rounded,
          color: running ? AppColors.alert : AppColors.inkSoft,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                formatLength(_clock.elapsed),
                style: const TextStyle(
                  fontSize: 28,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              Semantics(
                liveRegion: true,
                child: Text(
                  status,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.inkSoft,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_stage == _Stage.recording)
          IconButton(
            onPressed: _busy ? null : _pauseOrResume,
            tooltip: running ? 'Pause' : 'Resume',
            icon: Icon(running ? Icons.pause_rounded : Icons.mic_rounded),
          ),
      ],
    );
  }
}
