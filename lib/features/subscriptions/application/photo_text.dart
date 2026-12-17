import 'dart:math' as math;

/// One line of recognised text in a photo, in image pixels with the origin
/// at the top left.
class OcrLine {
  const OcrLine({
    required this.text,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    this.angle = 0,
  });

  final String text;
  final double left;
  final double top;
  final double width;
  final double height;

  /// Baseline slope in radians (positive when the line runs downhill).
  final double angle;

  double get centerX => left + width / 2;
  double get centerY => top + height / 2;
}

/// Recognised text of one photo or scanned page.
class OcrPage {
  const OcrPage({required this.lines, this.tables = const []});

  final List<OcrLine> lines;

  /// Table rows found by the recogniser, when it detects tables.
  final List<List<List<String>>> tables;
}

/// A reconstructed row of a photo: the words that sit on one line across the
/// page, left to right, with the tallest text height on that row.
class PhotoRow {
  const PhotoRow(this.text, this.height, this.top);

  final String text;
  final double height;
  final double top;
}

abstract final class PhotoRows {
  /// Groups recognised lines into rows. Photos are rarely perfectly level,
  /// so the page is first rotated by the typical baseline slope; otherwise a
  /// slight tilt splits one statement row in two or merges neighbours.
  static List<PhotoRow> build(List<OcrLine> lines) {
    final usable = lines.where((line) => line.text.trim().isNotEmpty).toList();
    if (usable.isEmpty) return const [];

    final slopes =
        usable
            .where((line) => line.width > line.height * 2)
            .map((line) => line.angle)
            .toList()
          ..sort();
    final angle = slopes.isEmpty ? 0.0 : slopes[slopes.length ~/ 2];
    final cosine = math.cos(angle);
    final sine = math.sin(angle);

    final placed = [
      for (final line in usable)
        (
          line: line,
          x: line.centerX * cosine + line.centerY * sine,
          y: -line.centerX * sine + line.centerY * cosine,
        ),
    ]..sort((a, b) => a.y.compareTo(b.y));

    final heights = usable.map((line) => line.height).toList()..sort();
    final typicalHeight = heights[heights.length ~/ 2];

    final rows = <List<({OcrLine line, double x, double y})>>[];
    for (final item in placed) {
      final row = rows.isEmpty ? null : rows.last;
      if (row != null) {
        final rowY =
            row.map((entry) => entry.y).reduce((a, b) => a + b) / row.length;
        final tolerance = math.max(
          typicalHeight * 0.55,
          math.min(item.line.height, typicalHeight * 1.5) * 0.5,
        );
        if ((item.y - rowY).abs() <= tolerance) {
          row.add(item);
          continue;
        }
      }
      rows.add([item]);
    }

    return [
      for (final row in rows)
        () {
          row.sort((a, b) => a.x.compareTo(b.x));
          return PhotoRow(
            row.map((entry) => entry.line.text.trim()).join('  '),
            row.map((entry) => entry.line.height).reduce(math.max),
            row.map((entry) => entry.line.top).reduce(math.min),
          );
        }(),
    ];
  }
}
