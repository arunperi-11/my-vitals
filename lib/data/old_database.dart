import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../family/family_member.dart';
import 'family_storage.dart';

/// Early versions kept everyone in one database. This moves them into
/// [storage] and then removes the database. It does nothing when there is no
/// database, and is safe to run again if it was interrupted.
Future<void> moveOutOfOldDatabase(
  FamilyStorage storage, {
  DatabaseFactory? factory,
  String? path,
}) async {
  factory ??= databaseFactory;
  path ??= p.join(await factory.getDatabasesPath(), 'my_vitals.db');
  if (!await factory.databaseExists(path)) return;

  final db = await factory.openDatabase(path);
  final List<Map<String, Object?>> rows;
  try {
    rows = await db.query('family_members', orderBy: 'id');
  } finally {
    await db.close();
  }

  final moved = {for (final m in (await storage.load()).members) m.id};
  for (final row in rows) {
    final number = row['id'] as int;
    final id = 'db-$number';
    if (moved.contains(id)) continue;
    await storage.save(
      FamilyMember(
        id: id,
        // Keeps the order in which they were added.
        addedAt: DateTime.utc(2026, 12, 20).add(Duration(seconds: number)),
        name: row['name'] as String,
        relationship:
            Relationship.values.asNameMap()[row['relationship']] ??
            Relationship.other,
        dateOfBirth: switch (row['date_of_birth']) {
          final String date => DateTime.parse(date),
          _ => null,
        },
        bloodGroup: BloodGroup.values.asNameMap()[row['blood_group']],
      ),
    );
  }
  await factory.deleteDatabase(path);
}
