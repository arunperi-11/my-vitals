/// Something kept about a sickness: typed, or spoken.
class Note {
  const Note({
    required this.id,
    required this.addedAt,
    this.text,
    this.voice,
    this.length = Duration.zero,
  });

  factory Note.typed(String text) {
    final now = DateTime.now();
    return Note(id: _idAt(now), addedAt: now, text: text);
  }

  factory Note.spoken(Duration length) {
    final now = DateTime.now();
    final id = _idAt(now);
    return Note(id: id, addedAt: now, voice: '$id.m4a', length: length);
  }

  static String _idAt(DateTime at) =>
      at.microsecondsSinceEpoch.toRadixString(36);

  final String id;
  final DateTime addedAt;

  /// Null for a voice message.
  final String? text;

  /// The name of the recording. Null for a typed note.
  final String? voice;

  /// How long the recording is.
  final Duration length;

  Map<String, Object?> toJson() => {
    'id': id,
    'addedAt': addedAt.toUtc().toIso8601String(),
    if (text != null) 'text': text,
    if (voice != null) 'voice': voice,
    if (voice != null) 'milliseconds': length.inMilliseconds,
  };

  /// Throws when [json] isn't a saved note.
  factory Note.fromJson(Map<String, Object?> json) => Note(
    id: json['id'] as String,
    addedAt: DateTime.parse(json['addedAt'] as String).toLocal(),
    text: json['text'] as String?,
    voice: json['voice'] as String?,
    length: Duration(milliseconds: json['milliseconds'] as int? ?? 0),
  );
}
