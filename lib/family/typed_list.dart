/// Adds what was typed to [current]. Commas, semicolons and new lines separate
/// several items. Blanks and repeats are ignored.
List<String> withTyped(List<String> current, String typed) {
  final result = [...current];
  for (final part in typed.split(RegExp(r'[,;\n]'))) {
    final item = part.replaceAll(RegExp(r'\s+'), ' ').trim();
    final repeated = result.any(
      (other) => other.toLowerCase() == item.toLowerCase(),
    );
    if (item.isNotEmpty && !repeated) result.add(item);
  }
  return result;
}
