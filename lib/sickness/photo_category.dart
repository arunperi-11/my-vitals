import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// What a photo of a sickness shows. Each has its own folder under `Photos`.
enum PhotoCategory {
  evidence(
    'Evidence',
    'Photos of symptoms, reports or test results.',
    Icons.medical_information_outlined,
  ),
  prescription(
    'Prescription',
    'Prescriptions from a doctor and medicine labels.',
    Icons.medication_outlined,
  ),
  bills(
    'Bills',
    'Bills and receipts for treatment.',
    Icons.receipt_long_outlined,
  );

  const PhotoCategory(this.label, this.description, this.icon);

  final String label;
  final String description;
  final IconData icon;

  /// The folder name. Kept apart from [label] so wording can change.
  String get folder => switch (this) {
    evidence => 'Evidence',
    prescription => 'Prescription',
    bills => 'Bills',
  };

  /// The category of [photo], or null for one added before categories.
  static PhotoCategory? of(File photo) {
    final folder = p.basename(p.dirname(photo.path));
    for (final category in values) {
      if (category.folder == folder) return category;
    }
    return null;
  }
}
