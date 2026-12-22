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

/// When the reminder for medicines taken at [time], [food], goes off.
({int hour, int minute}) remindAt(DoseTime time, Food food) =>
    switch ((time, food)) {
      (DoseTime.morning, Food.before) => (hour: 7, minute: 30),
      (DoseTime.morning, Food.after) => (hour: 10, minute: 0),
      (DoseTime.afternoon, Food.before) => (hour: 12, minute: 0),
      (DoseTime.afternoon, Food.after) => (hour: 14, minute: 0),
      (DoseTime.night, Food.before) => (hour: 19, minute: 0),
      (DoseTime.night, Food.after) => (hour: 21, minute: 0),
    };

/// Such as "7:30 AM".
String clockLabel(({int hour, int minute}) at) {
  final hour = at.hour % 12 == 0 ? 12 : at.hour % 12;
  final minute = at.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${at.hour < 12 ? 'AM' : 'PM'}';
}

/// Those taken before food first, as they're taken first; otherwise in the
/// order they were added.
List<Medicine> beforeFoodFirst(Iterable<Medicine> medicines) => [
  for (final food in Food.values) ...medicines.where((m) => m.food == food),
];

/// A medicine taken for a sickness.
class Medicine {
  const Medicine({
    required this.id,
    required this.name,
    required this.times,
    required this.food,
    required this.addedAt,
    this.photo,
    this.remind = false,
    this.days,
    this.dose,
  });

  factory Medicine.create({
    required String name,
    required List<DoseTime> times,
    required Food food,
    bool remind = true,
    int? days,
    String? dose,
  }) {
    final now = DateTime.now();
    return Medicine(
      id: now.microsecondsSinceEpoch.toRadixString(36),
      name: name,
      times: times,
      food: food,
      addedAt: now,
      remind: remind,
      days: days,
      dose: dose,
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

  /// Whether an alert goes off at each time it's taken.
  final bool remind;

  /// How many days the doctor said to take it, from the day it was added.
  /// Null for medicines saved before this was asked.
  final int? days;

  /// How much to take each time, such as "2.5 ml" or "1 tablet". Null when
  /// not given, and for medicines saved before this was asked.
  final String? dose;

  /// Such as "2.5 ml · After food", or the food alone without a dose.
  String get howToTake => [?dose, food.label].join(' · ');

  /// The day it was added, when taking it starts.
  DateTime get startedOn => DateTime(addedAt.year, addedAt.month, addedAt.day);

  /// The last day to take it, if [days] is known.
  DateTime? get lastDay => switch (days) {
    final days? => DateTime(
      startedOn.year,
      startedOn.month,
      startedOn.day + days - 1,
    ),
    null => null,
  };

  /// Whether it is taken on [day].
  bool takenOn(DateTime day) {
    final date = DateTime(day.year, day.month, day.day);
    final last = lastDay;
    return !date.isBefore(startedOn) && (last == null || !date.isAfter(last));
  }

  /// Whether every day of it has passed by [now].
  bool finishedBy(DateTime now) {
    final last = lastDay;
    return last != null && DateTime(now.year, now.month, now.day).isAfter(last);
  }

  /// Which day of [days] [now] is, counting from 1.
  int dayOf(DateTime now) =>
      DateTime.utc(now.year, now.month, now.day)
          .difference(
            DateTime.utc(startedOn.year, startedOn.month, startedOn.day),
          )
          .inDays +
      1;

  Medicine copyWith({
    String? name,
    List<DoseTime>? times,
    Food? food,
    String? Function()? photo,
    bool? remind,
    int? days,
    String? Function()? dose,
  }) => Medicine(
    id: id,
    name: name ?? this.name,
    times: times ?? this.times,
    food: food ?? this.food,
    addedAt: addedAt,
    photo: photo == null ? this.photo : photo(),
    remind: remind ?? this.remind,
    days: days ?? this.days,
    dose: dose == null ? this.dose : dose(),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'times': [for (final time in times) time.name],
    'food': food.name,
    'addedAt': addedAt.toUtc().toIso8601String(),
    'photo': photo,
    'remind': remind,
    'days': days,
    'dose': dose,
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
    // Saved before medicine reminders.
    remind: json['remind'] as bool? ?? false,
    days: json['days'] as int?,
    dose: json['dose'] as String?,
  );
}
