const minHeightCm = 80.0;
const maxHeightCm = 250.0;

bool isValidHeightCm(double cm) => cm >= minHeightCm && cm <= maxHeightCm;

double cmFromFeetInches(double feet, double inches) =>
    (feet * 12 + inches) * 2.54;

/// Rounds total inches first, so 5 ft 12 in never appears.
({int feet, int inches}) feetInchesFromCm(double cm) {
  final total = (cm / 2.54).round();
  return (feet: total ~/ 12, inches: total % 12);
}
