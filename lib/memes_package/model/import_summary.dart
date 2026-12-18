import 'package:meta/meta.dart';

/// What became of the files given to an import.
@immutable
class ImportSummary {
  const new({
    this.added = 0,
    this.duplicates = 0,
    this.unsupported = 0,
    this.rejected = 0,
    this.rejection,
  });

  final int added;

  /// Files whose content the pack already had.
  final int duplicates;

  /// Files that are not a format the app can keep.
  final int unsupported;

  /// Files that the rules of the pack turned away.
  final int rejected;

  /// Why the first of them was turned away, when the rules said why.
  final String? rejection;

  @override
  bool operator ==(Object other) =>
      other is ImportSummary &&
      other.added == added &&
      other.duplicates == duplicates &&
      other.unsupported == unsupported &&
      other.rejected == rejected &&
      other.rejection == rejection;

  @override
  int get hashCode =>
      Object.hash(added, duplicates, unsupported, rejected, rejection);

  @override
  String toString() =>
      'ImportSummary(added: $added, duplicates: $duplicates, '
      'unsupported: $unsupported, rejected: $rejected, '
      'rejection: $rejection)';
}
