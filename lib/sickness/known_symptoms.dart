/// A symptom offered on the sickness form, with what it means.
class KnownSymptom {
  const KnownSymptom(this.name, this.description);

  final String name;
  final String description;
}

/// The symptoms to choose from, in the order they are shown.
const knownSymptoms = [
  KnownSymptom(
    'Fever or chills',
    'A raised body temperature, sweating, or shivering.',
  ),
  KnownSymptom('Fatigue', 'Unusual tiredness, weakness, or low energy.'),
  KnownSymptom('Body aches', 'Sore muscles or joint pain.'),
  KnownSymptom('Headache', 'Dull or throbbing pain in the head or face.'),
  KnownSymptom(
    'Loss of appetite',
    'Not feeling hungry or noticing changes in taste and smell.',
  ),
  KnownSymptom('Cough', 'A dry tickle or a wet cough that brings up mucus.'),
  KnownSymptom('Sore throat', 'Pain, scratchiness, or trouble swallowing.'),
  KnownSymptom(
    'Runny or stuffy nose',
    'Nasal congestion, extra mucus, or frequent sneezing.',
  ),
  KnownSymptom(
    'Shortness of breath',
    'Feeling winded easily or having trouble catching your breath.',
  ),
  KnownSymptom(
    'Nausea or vomiting',
    'Feeling sick to your stomach or throwing up.',
  ),
  KnownSymptom('Diarrhea', 'Loose, watery stools.'),
  KnownSymptom('Abdominal cramps', 'Pain or bloating in the belly.'),
  KnownSymptom(
    'Dizziness or lightheadedness',
    'Often linked to fever or not drinking enough fluids.',
  ),
  KnownSymptom(
    'Skin rash or flushing',
    'Redness, warmth, or spots on the skin.',
  ),
  KnownSymptom(
    'Swollen glands',
    'Tender lumps in the neck, under the jaw, or in the armpits.',
  ),
];

/// The listed symptom [name] refers to, whatever its letter case.
KnownSymptom? knownSymptom(String name) {
  final wanted = name.trim().toLowerCase();
  for (final symptom in knownSymptoms) {
    if (symptom.name.toLowerCase() == wanted) return symptom;
  }
  return null;
}
