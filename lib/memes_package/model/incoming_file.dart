import 'dart:io';
import 'dart:typed_data';

/// A file offered to the app, from a picker or from another app.
///
/// It may live anywhere, so all that is known is its name and how to read it.
class IncomingFile {
  const new({required this.name, required this.readAsBytes});

  new file(File file)
    : name = file.uri.pathSegments.last,
      readAsBytes = file.readAsBytes;

  /// The name the file had where it came from.
  final String name;
  final Future<Uint8List> Function() readAsBytes;
}
