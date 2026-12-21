/// One time a family member was unwell.
class Sickness {
  const Sickness({
    required this.id,
    required this.symptoms,
    required this.startedOn,
    required this.addedAt,
  });

  factory Sickness.create({
    required List<String> symptoms,
    required DateTime startedOn,
  }) {
    final now = DateTime.now();
    return Sickness(
      id: now.microsecondsSinceEpoch.toRadixString(36),
      symptoms: symptoms,
      startedOn: startedOn,
      addedAt: now,
    );
  }

  /// The same sickness after editing. Everything kept for it stays with it.
  Sickness edited({
    required List<String> symptoms,
    required DateTime startedOn,
  }) => Sickness(
    id: id,
    symptoms: symptoms,
    startedOn: startedOn,
    addedAt: addedAt,
  );

  final String id;
  final List<String> symptoms;

  /// A day, with no time.
  final DateTime startedOn;
  final DateTime addedAt;

  /// Whether any symptom points to a fever, so temperature is worth tracking.
  bool get hasFever => hasFeverIn(symptoms);

  /// Whether any of [symptoms] points to a fever.
  static bool hasFeverIn(List<String> symptoms) => symptoms.any(
    (symptom) => _fever.hasMatch(symptom) && !_notFever.hasMatch(symptom),
  );

  static final _fever = RegExp(
    r'\b(fever\w*|feaver|febrile|pyrexia|hyperthermia|temp|temperature|'
    r'chills?|shiver(s|ing)?|rigou?rs?|flu|influenza|dengue|malaria|typhoid|'
    r'chikungunya|covid\w*)\b',
    caseSensitive: false,
  );

  /// Hay fever is an allergy and doesn't raise the temperature.
  static final _notFever = RegExp(
    r'\b(hay|no|without)\s+(fever|temp|temperature|chills?)\b',
    caseSensitive: false,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'symptoms': symptoms,
    'startedOn': startedOn.toIso8601String().substring(0, 10),
    'addedAt': addedAt.toUtc().toIso8601String(),
  };

  /// Throws when [json] isn't a saved sickness.
  factory Sickness.fromJson(Map<String, Object?> json) => Sickness(
    id: json['id'] as String,
    symptoms: (json['symptoms'] as List<Object?>).cast<String>().toList(),
    startedOn: DateTime.parse(json['startedOn'] as String),
    addedAt: DateTime.parse(json['addedAt'] as String).toLocal(),
  );
}
