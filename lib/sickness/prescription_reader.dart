import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'medicine.dart';

/// A piece of text read from a photo, with its corners in pixels from the
/// top left: top left, top right, bottom right, bottom left.
class TextPiece {
  const TextPiece(this.text, this.corners) : assert(corners.length == 8);

  /// A whole line of text, for lines read some other way.
  TextPiece.line(this.text, int index)
    : corners = [
        0,
        index * 40.0,
        1000,
        index * 40.0,
        1000,
        index * 40.0 + 30,
        0,
        index * 40.0 + 30,
      ];

  factory TextPiece.fromJson(Map<Object?, Object?> json) =>
      TextPiece(json['text']! as String, [
        for (final value in json['corners']! as List<Object?>)
          (value! as num).toDouble(),
      ]);

  final String text;
  final List<double> corners;

  /// How far its top edge slopes, in radians.
  double get slope =>
      math.atan2(corners[3] - corners[1], corners[2] - corners[0]);

  double get _width => math.sqrt(
    math.pow(corners[2] - corners[0], 2) + math.pow(corners[3] - corners[1], 2),
  );

  double get _height => math.sqrt(
    math.pow(corners[6] - corners[0], 2) + math.pow(corners[7] - corners[1], 2),
  );

  Map<String, Object> toJson() => {'text': text, 'corners': corners};
}

/// Reads the text in a photo on the phone itself.
abstract class TextReader {
  Future<List<TextPiece>> read(String path);
}

/// Apple's on-device text recognition, which also reads handwriting.
/// Nothing leaves the phone.
class VisionTextReader implements TextReader {
  static const _channel = MethodChannel('swasthya_one/text_reader');

  @override
  Future<List<TextPiece>> read(String path) async => [
    for (final piece
        in await _channel.invokeListMethod<Map<Object?, Object?>>(
              'read',
              path,
            ) ??
            const <Map<Object?, Object?>>[])
      TextPiece.fromJson(piece),
  ];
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
    this.dose,
    this.asNeeded = false,
  });

  final String name;

  /// How much to take each time, such as "2.5 ml" or "1 tablet".
  final String? dose;
  final Set<DoseTime> times;
  final Food? food;
  final int? days;

  /// Taken only when needed, such as "SOS" or "if fever".
  final bool asNeeded;

  /// Everything needed to add it was read.
  bool get complete =>
      name.isNotEmpty && times.isNotEmpty && food != null && days != null;

  @override
  String toString() =>
      'MedicineDraft($name, $dose, $times, $food, $days'
      '${asNeeded ? ', SOS' : ''})';
}

/// The kind of medicine, which starts each line of a prescription:
/// "Tab. Dolo 650", "2) Syp Ascoril".
final _form = RegExp(
  r'^(?:(?:rx|℞)\s*[:.]?\s*)?(?:\d{1,2}\s*[.)\]:-]?\s*)?'
  r'(tabs?|tablets?|caps?|capsules?|syp|syr|syrup|susp|suspension|inj|'
  r'injection|drops?|gtts?|oint|ointment|cream|gel|lotion|inhaler|'
  r'sachets?|powder|neb|nebuli[sz]ation|spray|soln|solution|respules?|'
  r'nebules?|rotacaps?|puffs?)\b\.?\s*',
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
  r'\b(tds|tid|t\.d\.s|qid|qds|thrice|three\s+times|four\s+times|'
  // "Thrice" with a pen mark over the T, read as "nrice".
  r'[nt]?h?rice\s+a\s+day)\b',
  caseSensitive: false,
);

/// "6 hourly", "every 8 hours", "q12h".
final _hourly = RegExp(
  r'\b(?:every\s+|q\s*)?(\d{1,2})\s*-?\s*(?:hourly|hrly|hours?|hrs?|h)\b',
  caseSensitive: false,
);

final _asNeeded = RegExp(
  r'\b(sos|prn|as\s+needed|when\s+needed|if\s+needed|if\s+required|'
  r'when\s+required)\b',
  caseSensitive: false,
);

/// "Use if fever > 100F": when needed, unless a number of days is given,
/// when it's taken on set times for those days.
final _onlyIf = RegExp(
  r'\b(use\s+if|if\s+fever|only\s+if)\b',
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
  '${_pattern.pattern}|${_hourly.pattern}|'
  r'\b(od|qd|bd|bid|tds|tid|qid|qds|hs|qhs|sos|once|twice|thrice|daily|'
  r'morning|afternoon|noon|night|bedtime|evening|after|before|empty|'
  r'for|hourly|sos|prn)\b|'
  r'\b\d+\s*(sachets?|respules?|nebules?|puffs?|drops?|tabs?|tablets?|'
  r'caps?|capsules?)\b|(?<![A-Za-z])[x×*]\s*\d|\b\d{1,3}\s*(days?|weeks?|wks?|months?)\b|[(\[]',
  caseSensitive: false,
);

/// The medicines on a prescription, from the pieces of text read from its
/// photo. A table, with a heading such as "Medicines · Frequency ·
/// Duration", is read row by row; anything else line by line.
List<MedicineDraft> readPrescriptionPieces(List<TextPiece> pieces) {
  final rows = rowsOf(pieces);
  return _readTable(rows) ??
      readPrescription([for (final row in rows) row.text]);
}

/// A row of text, left to right, once the photo is straightened.
class TextRow {
  TextRow(this.pieces);

  /// Each with its left and right edges, straightened.
  final List<({String text, double left, double right})> pieces;

  String get text => pieces.map((piece) => piece.text).join('  ');
}

/// [pieces] in rows, top to bottom, as if the photo were held straight.
List<TextRow> rowsOf(List<TextPiece> pieces) {
  if (pieces.isEmpty) return [];
  // The usual slope of the longer pieces is how the photo is tilted.
  final long = [
    for (final piece in pieces)
      if (piece._width > piece._height * 2) piece.slope,
  ]..sort();
  final tilt = long.isEmpty ? 0.0 : long[long.length ~/ 2];
  final (cos, sin) = (math.cos(tilt), math.sin(tilt));

  final placed = [
    for (final piece in pieces)
      () {
        final xs = <double>[], ys = <double>[];
        for (var i = 0; i < 8; i += 2) {
          final (x, y) = (piece.corners[i], piece.corners[i + 1]);
          xs.add(x * cos + y * sin);
          ys.add(-x * sin + y * cos);
        }
        final top = ys.reduce(math.min), bottom = ys.reduce(math.max);
        return (
          text: piece.text.trim(),
          left: xs.reduce(math.min),
          right: xs.reduce(math.max),
          top: top,
          bottom: bottom,
          middle: (top + bottom) / 2,
        );
      }(),
  ]..sort((a, b) => a.middle.compareTo(b.middle));

  // A piece joins the row whose middle it's level with.
  final rows =
      <
        List<
          ({
            String text,
            double left,
            double right,
            double top,
            double bottom,
            double middle,
          })
        >
      >[];
  for (final piece in placed) {
    if (piece.text.isEmpty) continue;
    final height = piece.bottom - piece.top;
    final row = rows.lastWhere((row) {
      final middle =
          row.map((p) => p.middle).reduce((a, b) => a + b) / row.length;
      final rowHeight = row.map((p) => p.bottom - p.top).reduce(math.min);
      return (piece.middle - middle).abs() < math.min(height, rowHeight) / 2;
    }, orElse: () => []);
    if (row.isEmpty) {
      rows.add([piece]);
    } else {
      row.add(piece);
    }
  }
  return [
    for (final row in rows)
      TextRow([
        for (final piece in row..sort((a, b) => a.left.compareTo(b.left)))
          (text: piece.text, left: piece.left, right: piece.right),
      ]),
  ];
}

final _medicineHeading = RegExp(
  r'^(medicines?|medications?|drugs?|name\s+of\s+(the\s+)?medicines?|rx|℞)$',
  caseSensitive: false,
);
final _otherHeading = RegExp(
  r'\b(quantity|qty|dose|dosage|frequency|freq|timing|when|duration|days|'
  r'instructions?|directions?|remarks?)\b',
  caseSensitive: false,
);

/// What ends the table: the advice and notes under it.
final _afterTable = RegExp(
  r'^\W*(instructions?|advice|advise|investigations?|review|follow|'
  r'next\s+visit|signature|notes?|diet|tests?)\b',
  caseSensitive: false,
);

/// The medicines in a table, or null when there's no table.
List<MedicineDraft>? _readTable(List<TextRow> rows) {
  for (final (index, heading) in rows.indexed) {
    final names = heading.pieces.where(
      (piece) => _medicineHeading.hasMatch(piece.text.trim()),
    );
    final others = heading.pieces.where(
      (piece) => _otherHeading.hasMatch(piece.text),
    );
    if (names.isEmpty || others.isEmpty) continue;
    final name = names.first;
    final next = others
        .where((piece) => piece.left > name.right)
        .map((piece) => piece.left)
        .fold<double?>(null, (a, b) => a == null ? b : math.min(a, b));
    if (next == null) continue;
    // The name column ends halfway to the next heading.
    final edge = (name.right + next) / 2;

    final body = <TextRow>[];
    for (final row in rows.skip(index + 1)) {
      if (_afterTable.hasMatch(row.text)) break;
      body.add(row);
    }
    // The piece naming a kind of medicine, if any: a generic name can sit
    // beside it in the same row.
    String nameText(TextRow row) {
      final named = [
        for (final piece in row.pieces)
          if ((piece.left + piece.right) / 2 < edge &&
              !RegExp(r'^\d{1,2}[.)]?$').hasMatch(piece.text))
            piece.text,
      ];
      return named.firstWhere(_form.hasMatch, orElse: () => named.join(' '));
    }

    bool hasNumber(TextRow row) => row.pieces.any(
      (piece) =>
          piece.right < edge && RegExp(r'^\d{1,2}[.)]?$').hasMatch(piece.text),
    );

    // A row naming a kind of medicine starts the next one. Without any,
    // each numbered row does.
    final byKind = body.any((row) => _form.hasMatch(nameText(row)));
    final records = <List<TextRow>>[];
    for (final row in body) {
      final starts = byKind
          ? _form.hasMatch(nameText(row))
          : hasNumber(row) && nameText(row).isNotEmpty;
      if (starts) {
        records.add([row]);
      } else if (records.isNotEmpty) {
        records.last.add(row);
      }
    }
    return [
      for (final record in records)
        ?_draft(
          nameText(record.first),
          record.map((row) => row.text).join('  '),
          // How much is in the columns after the name, not the bottle size
          // beside it: "Babygesic (15 ml)  1.5 ml".
          doseFrom: [
            for (final row in record)
              for (final piece in row.pieces)
                if ((piece.left + piece.right) / 2 >= edge) piece.text,
          ].join('  '),
        ),
    ];
  }
  return null;
}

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
  return _draft(first, text);
}

/// A medicine named at the start of [named], taken as [text] says.
MedicineDraft? _draft(String named, String text, {String? doseFrom}) {
  // A strength in brackets is part of the name: "Fenixa (30 mg)".
  final first = named
      .replaceFirst(_form, '')
      .replaceAllMapped(
        RegExp(r'\((\d+(?:\.\d+)?\s*(?:mg|mcg|g))\)', caseSensitive: false),
        (match) => match.group(1)!,
      )
      .trim();
  final cut = _instructions.firstMatch(first);
  final name = (cut == null ? first : first.substring(0, cut.start))
      .replaceAll(RegExp(r'[\s\-–—:,.;]+$'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (!RegExp('[A-Za-z]{2}').hasMatch(name)) return null;
  final days = _daysIn(text);
  final asNeeded =
      _asNeeded.hasMatch(text) || (days == null && _onlyIf.hasMatch(text));
  return MedicineDraft(
    name: name.length > 80 ? name.substring(0, 80).trim() : name,
    dose: _doseIn(
      // Not a bottle size in brackets: "Babygesic (15 ml)".
      doseFrom ?? text.replaceAll(RegExp(r'\([^()]{0,30}\)'), ' '),
    ),
    times: _timesIn(text),
    food: _foodIn(text),
    // Taken when needed, it has no set number of days.
    days: asNeeded ? null : days,
    asNeeded: asNeeded,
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
  if (_hourly.firstMatch(text) case final every?) {
    return switch (int.parse(every.group(1)!)) {
      <= 8 => DoseTime.values.toSet(),
      <= 12 => {DoseTime.morning, DoseTime.night},
      _ => {DoseTime.morning},
    };
  }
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

/// How much to take each time: "2.5 ml", "½ tablet", "2 drops".
final _dose = RegExp(
  r'(?<![\d.,/])(\d{1,3}(?:\.\d{1,2})?|½|1/2)\s*'
  r'(ml|drops?|tabs?|tablets?|caps?|capsules?|sachets?|respules?|nebules?|'
  r'puffs?|tsp|teaspoons?|units?)\b',
  caseSensitive: false,
);

String? _doseIn(String text) {
  final match = _dose.firstMatch(text);
  if (match == null) return null;
  final amount = match.group(1)! == '1/2' ? '½' : match.group(1)!;
  final unit = switch (match.group(2)!.toLowerCase()) {
    'ml' => 'ml',
    'tsp' || 'teaspoon' || 'teaspoons' => 'tsp',
    'tab' || 'tabs' || 'tablet' || 'tablets' => 'tablet',
    'cap' || 'caps' || 'capsule' || 'capsules' => 'capsule',
    final other =>
      other.endsWith('s') ? other.substring(0, other.length - 1) : other,
  };
  // "1 sachets" is one sachet; "2 drops", two.
  final plural =
      !const {'ml', 'tsp'}.contains(unit) &&
      double.tryParse(amount) != null &&
      double.parse(amount) > 1;
  return '$amount $unit${plural ? 's' : ''}';
}
