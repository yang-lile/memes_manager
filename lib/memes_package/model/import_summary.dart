import 'package:meta/meta.dart';

/// What became of the files given to an import.
@immutable
class ImportSummary {
  const new({this.added = 0, this.duplicates = 0, this.unsupported = 0});

  final int added;

  /// Files whose content the pack already had.
  final int duplicates;

  /// Files that are not a format the app can keep.
  final int unsupported;

  @override
  bool operator ==(Object other) =>
      other is ImportSummary &&
      other.added == added &&
      other.duplicates == duplicates &&
      other.unsupported == unsupported;

  @override
  int get hashCode => Object.hash(added, duplicates, unsupported);

  @override
  String toString() =>
      'ImportSummary(added: $added, duplicates: $duplicates, '
      'unsupported: $unsupported)';
}
