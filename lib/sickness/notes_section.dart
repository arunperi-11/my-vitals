import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../family/family_member.dart';
import '../family/family_store.dart';
import '../family/form_parts.dart';
import '../theme/app_colors.dart';
import '../theme/confirm_dialog.dart';
import '../theme/section_heading.dart';
import 'add_note_sheet.dart';
import 'note.dart';
import 'record_voice_sheet.dart';
import 'sickness.dart';
import 'voice.dart';

/// Typed notes and voice messages about one sickness.
class NotesSection extends StatefulWidget {
  const NotesSection({
    super.key,
    required this.store,
    required this.member,
    required this.sickness,
  });

  final FamilyStore store;
  final FamilyMember member;
  final Sickness sickness;

  @override
  State<NotesSection> createState() => _NotesSectionState();
}

class _NotesSectionState extends State<NotesSection> {
  static const _softStyle = TextStyle(fontSize: 13, color: AppColors.inkSoft);

  /// Newest first. Null until read.
  List<Note>? _notes;
  bool _unreadable = false;
  String? _failure;

  /// Made when first needed. It plays one message at a time.
  VoicePlayer? _player;
  final _listening = <StreamSubscription<void>>[];

  /// The message that is playing or paused.
  String? _current;
  bool _playing = false;
  Duration _position = Duration.zero;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    for (final subscription in _listening) {
      unawaited(subscription.cancel());
    }
    unawaited(_player?.dispose());
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final notes = await widget.store.loadNotes(
        widget.member,
        widget.sickness,
      );
      if (mounted) setState(() => _notes = notes.reversed.toList());
    } catch (error, stack) {
      _report(error, stack);
      if (mounted) setState(() => _unreadable = true);
    }
  }

  void _report(Object error, StackTrace stack) => FlutterError.reportError(
    FlutterErrorDetails(exception: error, stack: stack),
  );

  Future<void> _add(Note note, {String? recording}) async {
    await widget.store.addNote(
      widget.member,
      widget.sickness,
      note,
      recording: recording,
    );
    if (mounted) {
      setState(() {
        _notes = [note, ...?_notes];
        _failure = null;
      });
    }
  }

  Future<void> _record() async {
    await _stopPlaying();
    if (!mounted) return;
    await showRecordVoiceSheet(
      context,
      onSave: (path, length) => _add(Note.spoken(length), recording: path),
    );
  }

  Future<void> _delete(Note note) async {
    final spoken = note.voice != null;
    final confirmed = await confirm(
      context,
      title: spoken ? 'Delete voice message?' : 'Delete note?',
      message:
          'This permanently deletes the ${spoken ? 'voice message' : 'note'} '
          "from ${_when(note.addedAt)}. It can't be undone.",
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    try {
      if (_current == note.id) await _stopPlaying();
      await widget.store.deleteNote(widget.member, widget.sickness, note);
      if (!mounted) return;
      setState(() {
        _notes = [...?_notes?.where((other) => other.id != note.id)];
        _failure = null;
      });
    } catch (error, stack) {
      _report(error, stack);
      if (mounted) {
        setState(() => _failure = "Couldn't delete. Please try again.");
      }
    }
  }

  VoicePlayer _makePlayer() {
    final player = newVoicePlayer();
    _listening
      ..add(
        player.position.listen((position) {
          if (mounted) setState(() => _position = position);
        }),
      )
      ..add(player.finished.listen((_) => _showStopped()));
    return player;
  }

  void _showStopped() {
    if (!mounted) return;
    setState(() {
      _current = null;
      _playing = false;
      _position = Duration.zero;
    });
  }

  Future<void> _stopPlaying() async {
    if (_current == null) return;
    await _player?.stop();
    _showStopped();
  }

  Future<void> _playOrPause(Note note) async {
    final player = _player ??= _makePlayer();
    setState(() => _failure = null);
    try {
      if (_current == note.id) {
        await (_playing ? player.pause() : player.resume());
        if (mounted) setState(() => _playing = !_playing);
        return;
      }
      await _stopPlaying();
      if (!mounted) return;
      setState(() {
        _current = note.id;
        _playing = true;
      });
      await player.play(
        widget.store.voiceFile(widget.member, widget.sickness, note).path,
      );
    } catch (error, stack) {
      _report(error, stack);
      _showStopped();
      if (mounted) {
        setState(() => _failure = "This voice message couldn't be played.");
      }
    }
  }

  String _when(DateTime at) {
    final words = MaterialLocalizations.of(context);
    final time = words.formatTimeOfDay(
      TimeOfDay.fromDateTime(at),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return '${words.formatShortDate(at)}, $time';
  }

  @override
  Widget build(BuildContext context) {
    final notes = _notes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          title: 'Notes',
          addTooltip: 'Add note',
          // Adding to notes that couldn't be read would replace them.
          onAdd: notes == null
              ? null
              : () => showAddNoteSheet(
                  context,
                  onSave: (text) => _add(Note.typed(text)),
                ),
          extra: IconButton.filled(
            onPressed: notes == null ? null : _record,
            tooltip: 'Record voice message',
            icon: const Icon(Icons.mic_rounded),
          ),
        ),
        const SizedBox(height: 8),
        Material(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: notes == null || notes.isEmpty
                ? const EdgeInsets.all(16)
                : const EdgeInsets.fromLTRB(16, 4, 8, 4),
            child: _unreadable
                ? const ErrorText(
                    "The notes couldn't be read. They are still on this "
                    'device.',
                  )
                : notes == null || notes.isEmpty
                ? Text(
                    notes == null
                        ? ''
                        : 'No notes yet. Press + to type one, or the '
                              'microphone to record a voice message.',
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.inkSoft,
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (index, note) in notes.indexed) ...[
                        if (index > 0)
                          const Divider(
                            height: 1.5,
                            thickness: 1.5,
                            endIndent: 8,
                            color: AppColors.mist,
                          ),
                        _buildNote(note),
                      ],
                    ],
                  ),
          ),
        ),
        if (_failure case final failure?) ErrorText(failure),
      ],
    );
  }

  Widget _buildNote(Note note) {
    final when = _when(note.addedAt);
    return Padding(
      key: ValueKey('note-${note.id}'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: note.voice == null
                ? MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          note.text ?? '',
                          style: const TextStyle(fontSize: 15, height: 1.35),
                        ),
                        const SizedBox(height: 4),
                        Text(when, style: _softStyle),
                      ],
                    ),
                  )
                : _buildVoice(note, when),
          ),
          IconButton(
            onPressed: () => _delete(note),
            tooltip: note.voice == null
                ? 'Delete note from $when'
                : 'Delete voice message from $when',
            icon: const Icon(
              Icons.delete_outline_rounded,
              size: 20,
              color: AppColors.inkSoft,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVoice(Note note, String when) {
    final current = _current == note.id;
    final playing = current && _playing;
    final total = math.max(1, note.length.inMilliseconds);
    final length = formatLength(note.length);
    return Row(
      children: [
        IconButton.filledTonal(
          onPressed: () => _playOrPause(note),
          tooltip: playing ? 'Pause voice message' : 'Play voice message',
          style: IconButton.styleFrom(
            backgroundColor: AppColors.leaf,
            foregroundColor: AppColors.ink,
          ),
          icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (current)
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    overlayShape: SliderComponentShape.noOverlay,
                    activeTrackColor: AppColors.green,
                    inactiveTrackColor: AppColors.leaf,
                    thumbColor: AppColors.ink,
                  ),
                  child: Slider(
                    value: _position.inMilliseconds.clamp(0, total).toDouble(),
                    max: total.toDouble(),
                    semanticFormatterCallback: (value) =>
                        formatLength(Duration(milliseconds: value.round())),
                    onChanged: (value) {
                      final position = Duration(milliseconds: value.round());
                      setState(() => _position = position);
                      unawaited(_player?.seek(position));
                    },
                  ),
                )
              else
                const Text(
                  'Voice message',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              const SizedBox(height: 2),
              Text(
                current
                    ? '${formatLength(_position)} / $length'
                    : '$length · $when',
                style: _softStyle,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
