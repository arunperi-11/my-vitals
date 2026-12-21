/// When in the day a medicine is taken.
enum DoseTime {
  morning('Morning'),
  afternoon('Afternoon'),
  night('Night');

  const DoseTime(this.label);

  final String label;
}

/// Whether a medicine is taken before or after food.
enum Food {
  before('Before food'),
  after('After food');

  const Food(this.label);

  final String label;
}

/// A medicine taken for a sickness.
class Medicine {
  const Medicine({
    required this.id,
    required this.name,
    required this.times,
    required this.food,
    required this.addedAt,
    this.photo,
  });

  factory Medicine.create({
    required String name,
    required List<DoseTime> times,
    required Food food,
  }) {
    final now = DateTime.now();
    return Medicine(
      id: now.microsecondsSinceEpoch.toRadixString(36),
      name: name,
      times: times,
      food: food,
      addedAt: now,
    );
  }

  final String id;
  final String name;

  /// In the order of the day.
  final List<DoseTime> times;
  final Food food;
  final DateTime addedAt;

  /// The name of its photo in the `Medicines` folder, if it has one.
  final String? photo;

  Medicine copyWith({
    String? name,
    List<DoseTime>? times,
    Food? food,
    String? Function()? photo,
  }) => Medicine(
    id: id,
    name: name ?? this.name,
    times: times ?? this.times,
    food: food ?? this.food,
    addedAt: addedAt,
    photo: photo == null ? this.photo : photo(),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'times': [for (final time in times) time.name],
    'food': food.name,
    'addedAt': addedAt.toUtc().toIso8601String(),
    'photo': photo,
  };

  /// Throws when [json] isn't a saved medicine.
  factory Medicine.fromJson(Map<String, Object?> json) => Medicine(
    id: json['id'] as String,
    name: json['name'] as String,
    times: [
      for (final time in json['times'] as List<Object?>)
        DoseTime.values.byName(time as String),
    ],
    food: Food.values.byName(json['food'] as String),
    addedAt: DateTime.parse(json['addedAt'] as String).toLocal(),
    photo: json['photo'] as String?,
  );
}
