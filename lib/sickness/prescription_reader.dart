import 'package:flutter/services.dart';

import 'medicine.dart';

/// Reads the text in a photo, line by line, on the phone itself.
abstract class TextReader {
  Future<List<String>> read(String path);
}

/// Apple's on-device text recognition, which also reads handwriting.
/// Nothing leaves the phone.
class VisionTextReader implements TextReader {
  static const _channel = MethodChannel('my_vitals/text_reader');

  @override
  Future<List<String>> read(String path) async =>
      await _channel.invokeListMethod<String>('read', path) ?? const [];
}

/// Swapped in tests.
TextReader textReader = VisionTextReader();

/// A medicine as read from a prescription: whatever could be made out. Each
/// is checked by the person before it's added.
class MedicineDraft {
  const MedicineDraft({
    required this.name,
    this.times = const {},
    this.food,
    this.days,
  });

  final String name;
  final Set<DoseTime> times;
  final Food? food;
  final int? days;

  /// Everything needed to add it was read.
  bool get complete =>
      name.isNotEmpty && times.isNotEmpty && food != null && days != null;

  @override
  String toString() => 'MedicineDraft($name, $times, $food, $days)';
}

/// The kind of medicine, which starts each line of a prescription:
/// "Tab. Dolo 650", "2) Syp Ascoril".
final _form = RegExp(
  r'^(?:(?:rx|℞)\s*[:.]?\s*)?(?:\d{1,2}\s*[.)\]:-]\s*)?'
  r'(tabs?|tablets?|caps?|capsules?|syp|syr|syrup|susp|suspension|inj|'
  r'injection|drops?|gtts?|oint|ointment|cream|gel|lotion|inhaler|'
  r'sachet|powder|neb|nebuli[sz]ation|spray|soln|solution)\b\.?\s*',
  caseSensitive: false,
);

/// "1." or "2)" before a name, in a numbered list.
final _numbered = RegExp(r'^\d{1,2}\s*[.)\]]\s*(?=[A-Za-z])');

/// A dose such as 1-0-1 or ½-0-½: morning, afternoon, night. Four parts
/// count the evening as night.
final _pattern = RegExp(
  r'(?<![\d/])([01½]|1/2)\s*[-–—]\s*([01½]|1/2)\s*[-–—]\s*([01½]|1/2)'
  r'(?:\s*[-–—]\s*([01½]|1/2))?(?![\d/])',
);

final _once = RegExp(
  r'\b(od|qd|once\s+(a\s+)?(day|daily)|once)\b',
  caseSensitive: false,
);
final _twice = RegExp(
  r'\b(bd|bid|b\.d|twice(\s+(a\s+)?(day|daily))?)\b',
  caseSensitive: false,
);
final _thrice = RegExp(
  r'\b(tds|tid|t\.d\.s|qid|qds|thrice|three\s+times|four\s+times)\b',
  caseSensitive: false,
);
final _morning = RegExp(r'\b(morning|breakfast|am)\b', caseSensitive: false);
final _afternoon = RegExp(r'\b(afternoon|noon|lunch)\b', caseSensitive: false);
final _night = RegExp(
  r'\b(night|bedtime|bed\s*time|dinner|evening|hs|qhs|pm)\b',
  caseSensitive: false,
);

final _after = RegExp(
  r'\b(after\s+(food|meals?|breakfast|lunch|dinner|eating)|pc|a/f|af)\b',
  caseSensitive: false,
);
final _before = RegExp(
  r'\b(before\s+(food|meals?|breakfast|lunch|dinner|eating)|'
  r'empty\s+stomach|ac|b/f|bf)\b',
  caseSensitive: false,
);

final _forDays = RegExp(r'\b(\d{1,3})\s*(days?|d)\b', caseSensitive: false);
final _forWeeks = RegExp(
  r'\b(\d{1,2}|a|one)\s*(weeks?|wks?|w)\b',
  caseSensitive: false,
);
final _forMonths = RegExp(r'\b(\d|a|one)\s*months?\b', caseSensitive: false);

/// "x 5" or "× 5", for five days, but not "x 5 ml".
final _times = RegExp(
  r'(?<![A-Za-z])[x×*]\s*(\d{1,3})\b(?!\s*(mg|ml|g|mcg|tabs?|units?)\b)',
  caseSensitive: false,
);

/// Where the instructions start, so the name ends there.
final _instructions = RegExp(
  '${_pattern.pattern}|'
  r'\b(od|qd|bd|bid|tds|tid|qid|qds|hs|qhs|sos|once|twice|thrice|daily|'
  r'morning|afternoon|noon|night|bedtime|evening|after|before|empty|'
  r'for)\b|(?<![A-Za-z])[x×*]\s*\d|\b\d{1,3}\s*(days?|weeks?|wks?|months?)\b|[(\[]',
  caseSensitive: false,
);

/// The medicines in the text of a prescription, as read line by line.
/// Instructions on the lines after a medicine's name count for it.
List<MedicineDraft> readPrescription(List<String> lines) {
  final cleaned = [
    for (final line in lines)
      if (line.replaceAll(RegExp(r'\s+'), ' ').trim() case final text
          when text.isNotEmpty)
        text,
  ];

  // Each medicine starts where a line names its kind or is numbered.
  final blocks = <List<String>>[];
  for (final line in cleaned) {
    if (_form.hasMatch(line) || _numbered.hasMatch(line)) {
      blocks.add([line]);
    } else if (blocks.isNotEmpty && !_startsAnother(line)) {
      blocks.last.add(line);
    }
  }
  // Without such lines, any line with a dose names a medicine.
  if (blocks.isEmpty) {
    for (final line in cleaned) {
      if (_pattern.hasMatch(line) ||
          _twice.hasMatch(line) ||
          _thrice.hasMatch(line)) {
        blocks.add([line]);
      }
    }
  }
  return [for (final block in blocks) ?_draftOf(block)];
}

/// A heading or signature, which ends the medicine before it.
bool _startsAnother(String line) => RegExp(
  r'^(advice|advise|diagnosis|dx|review|follow|next\s+visit|signature|'
  r'dr\.?\s|investigations?|tests?|c/o|complaints?)\b',
  caseSensitive: false,
).hasMatch(line);

MedicineDraft? _draftOf(List<String> block) {
  final text = block.join(' ');
  var first = block.first
      .replaceFirst(_form, '')
      .replaceFirst(_numbered, '')
      .trim();
  // A kind alone on its line, with the name on the next.
  if (first.isEmpty && block.length > 1) first = block[1];
  final cut = _instructions.firstMatch(first);
  final name = (cut == null ? first : first.substring(0, cut.start))
      .replaceAll(RegExp(r'[\s\-–—:,.;]+$'), '')
      .trim();
  if (!RegExp('[A-Za-z]{2}').hasMatch(name)) return null;
  return MedicineDraft(
    name: name.length > 80 ? name.substring(0, 80).trim() : name,
    times: _timesIn(text),
    food: _foodIn(text),
    days: _daysIn(text),
  );
}

Set<DoseTime> _timesIn(String text) {
  // Said in words, such as "at night", wins: "OD at night" is the night.
  final said = {
    if (_morning.hasMatch(text)) DoseTime.morning,
    if (_afternoon.hasMatch(text)) DoseTime.afternoon,
    if (_night.hasMatch(text)) DoseTime.night,
  };
  if (_pattern.firstMatch(text) case final match?) {
    bool taken(int group) => switch (match.group(group)) {
      final part? => part != '0',
      null => false,
    };
    return {
      if (taken(1)) DoseTime.morning,
      if (taken(2)) DoseTime.afternoon,
      if (taken(3) || taken(4)) DoseTime.night,
    };
  }
  if (said.isNotEmpty) return said;
  if (_thrice.hasMatch(text)) return DoseTime.values.toSet();
  if (_twice.hasMatch(text)) return {DoseTime.morning, DoseTime.night};
  if (_once.hasMatch(text)) return {DoseTime.morning};
  return {};
}

Food? _foodIn(String text) {
  final after = _after.firstMatch(text);
  final before = _before.firstMatch(text);
  if (after != null && before != null) {
    return after.start < before.start ? Food.after : Food.before;
  }
  if (after != null) return Food.after;
  if (before != null) return Food.before;
  return null;
}

int? _daysIn(String text) {
  int count(String number) => switch (number.toLowerCase()) {
    'a' || 'one' => 1,
    final digits => int.parse(digits),
  };
  final days = switch ((
    _forDays.firstMatch(text),
    _forWeeks.firstMatch(text),
    _forMonths.firstMatch(text),
    _times.firstMatch(text),
  )) {
    (final days?, _, _, _) => count(days.group(1)!),
    (_, final weeks?, _, _) => count(weeks.group(1)!) * 7,
    (_, _, final months?, _) => count(months.group(1)!) * 30,
    (_, _, _, final times?) => count(times.group(1)!),
    _ => null,
  };
  return days != null && days >= 1 && days <= 365 ? days : null;
}
