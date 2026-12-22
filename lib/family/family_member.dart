enum Relationship {
  self('Me'),
  spouse('Spouse'),
  father('Father'),
  mother('Mother'),
  son('Son'),
  daughter('Daughter'),
  brother('Brother'),
  sister('Sister'),
  grandparent('Grandparent'),
  other('Other');

  const Relationship(this.label);

  final String label;

  /// The gender this relationship says, if it says one.
  Gender? get gender => switch (this) {
    father || son || brother => Gender.male,
    mother || daughter || sister => Gender.female,
    _ => null,
  };

  /// Place in the family list: me, then spouse, then children, then the rest.
  int get listOrder => switch (this) {
    self => 0,
    spouse => 1,
    son || daughter => 2,
    _ => 3,
  };
}

enum Gender {
  male('Male'),
  female('Female');

  const Gender(this.label);

  final String label;
}

enum BloodGroup {
  aPositive('A+'),
  aNegative('A−'),
  bPositive('B+'),
  bNegative('B−'),
  abPositive('AB+'),
  abNegative('AB−'),
  oPositive('O+'),
  oNegative('O−');

  const BloodGroup(this.label);

  final String label;
}

enum HeightUnit {
  cm('Cms', 20, 275),

  /// Entered as feet and inches, and kept as the total in inches.
  inch('Feet', 8, 108);

  const HeightUnit(this.label, this.min, this.max);

  final String label;
  final double min;
  final double max;

  double convert(double value, HeightUnit to) => this == to
      ? value
      : to == cm
      ? value * 2.54
      : value / 2.54;
}

enum WeightUnit {
  kg('Kgs', 0.3, 500),
  lb('Lbs', 0.7, 1100);

  const WeightUnit(this.label, this.min, this.max);

  final String label;
  final double min;
  final double max;

  double convert(double value, WeightUnit to) => this == to
      ? value
      : to == kg
      ? value * 0.45359237
      : value / 0.45359237;
}

enum TemperatureUnit {
  celsius('°C', 30, 45),
  fahrenheit('°F', 86, 113);

  const TemperatureUnit(this.label, this.min, this.max);

  final String label;
  final double min;
  final double max;

  double convert(double value, TemperatureUnit to) => this == to
      ? value
      : to == celsius
      ? (value - 32) / 1.8
      : value * 1.8 + 32;
}

/// Offered in the health conditions list. Anything else is typed in by hand.
const knownConditions = [
  'Anaemia',
  'Anxiety',
  'Arthritis',
  'Asthma',
  'Cancer',
  'Chronic kidney disease',
  'COPD',
  'Depression',
  'Diabetes (type 1)',
  'Diabetes (type 2)',
  'Epilepsy',
  'Fatty liver disease',
  'Heart disease',
  'High blood pressure',
  'High cholesterol',
  'Migraine',
  'Obesity',
  'Osteoporosis',
  'PCOS',
  'Sleep apnoea',
  'Stroke',
  'Thyroid disorder',
  'Tuberculosis',
];

const maxConditionLength = 50;

class FamilyMember {
  const FamilyMember({
    this.id,
    this.addedAt,
    required this.name,
    required this.relationship,
    this.dateOfBirth,
    this.chosenGender,
    this.bloodGroup,
    this.height,
    this.weight,
    this.conditions = const [],
    this.allergies,
  });

  /// Both are null until the member has been saved.
  final String? id;
  final DateTime? addedAt;

  final String name;
  final Relationship relationship;
  final DateTime? dateOfBirth;

  /// Chosen on the form, for a relationship that doesn't say it, such as
  /// Me or Spouse. Null when not chosen.
  final Gender? chosenGender;

  /// From the relationship where it says it, such as Son; otherwise as
  /// chosen. Null when not known.
  Gender? get gender => relationship.gender ?? chosenGender;

  /// Null when it isn't known.
  final BloodGroup? bloodGroup;

  /// From before the height tracker, with no date. No longer shown. Kept so
  /// heights saved earlier aren't lost.
  final (double, HeightUnit)? height;

  /// From before the weight tracker, with no date. No longer shown. Kept so weights saved earlier aren't lost.
  final (double, WeightUnit)? weight;

  final List<String> conditions;

  /// Null when the question hasn't been answered, and empty for no allergies.
  final List<String>? allergies;

  FamilyMember withIdentity(String id, DateTime addedAt) => FamilyMember(
    id: id,
    addedAt: addedAt,
    name: name,
    relationship: relationship,
    dateOfBirth: dateOfBirth,
    chosenGender: chosenGender,
    bloodGroup: bloodGroup,
    height: height,
    weight: weight,
    conditions: conditions,
    allergies: allergies,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'addedAt': addedAt?.toUtc().toIso8601String(),
    'name': name,
    'relationship': relationship.name,
    // The date only, so it never shifts with the time zone.
    'dateOfBirth': dateOfBirth?.toIso8601String().substring(0, 10),
    'gender': chosenGender?.name,
    'bloodGroup': bloodGroup?.name,
    'height': switch (height) {
      (final value, final unit) => {'value': value, 'unit': unit.name},
      null => null,
    },
    'weight': switch (weight) {
      (final value, final unit) => {'value': value, 'unit': unit.name},
      null => null,
    },
    'conditions': conditions,
    'allergies': allergies,
  };

  /// Throws when [json] isn't a saved member.
  factory FamilyMember.fromJson(Map<String, Object?> json) => FamilyMember(
    id: json['id'] as String,
    addedAt: DateTime.parse(json['addedAt'] as String),
    name: json['name'] as String,
    relationship:
        Relationship.values.asNameMap()[json['relationship']] ??
        Relationship.other,
    dateOfBirth: switch (json['dateOfBirth']) {
      final String date => DateTime.parse(date),
      _ => null,
    },
    chosenGender: Gender.values.asNameMap()[json['gender']],
    bloodGroup: BloodGroup.values.asNameMap()[json['bloodGroup']],
    height: switch (json['height']) {
      {'value': final num value, 'unit': final String unit} => (
        value.toDouble(),
        HeightUnit.values.byName(unit),
      ),
      _ => null,
    },
    weight: switch (json['weight']) {
      {'value': final num value, 'unit': final String unit} => (
        value.toDouble(),
        WeightUnit.values.byName(unit),
      ),
      _ => null,
    },
    conditions: [
      for (final condition in json['conditions'] as List? ?? const [])
        condition as String,
    ],
    allergies: switch (json['allergies']) {
      final List<Object?> allergies => [
        for (final allergy in allergies) allergy as String,
      ],
      _ => null,
    },
  );

  /// Up to two letters for the avatar, such as "AP".
  String get initials {
    final words = name.trim().split(RegExp(r'\s+'));
    String first(String word) =>
        word.isEmpty ? '' : String.fromCharCode(word.runes.first).toUpperCase();
    return words.length == 1
        ? first(words.first)
        : first(words.first) + first(words.last);
  }

  /// Full months since birth.
  int? _monthsOn(DateTime day) {
    final born = dateOfBirth;
    if (born == null) return null;
    final months = (day.year - born.year) * 12 + day.month - born.month;
    return day.day < born.day ? months - 1 : months;
  }

  /// Whole years on [day], or null without a date of birth.
  int? yearsOn(DateTime day) => switch (_monthsOn(day)) {
    final months? => months ~/ 12,
    null => null,
  };

  /// Age in years and months, such as "38y 5m". Null before birth.
  String? exactAgeOn(DateTime day) {
    final months = _monthsOn(day);
    if (months == null || months < 0) return null;
    return months < 12 ? '${months}m' : '${months ~/ 12}y ${months % 12}m';
  }

  /// Age in years, or in months for children under two.
  String? ageOn(DateTime today) {
    final months = _monthsOn(today);
    if (months == null) return null;
    if (months < 1) return 'Under 1 month';
    if (months < 24) return months == 1 ? '1 month' : '$months months';
    return '${months ~/ 12} years';
  }
}
