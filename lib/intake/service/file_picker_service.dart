import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:memes_manager/memes_package/backup/pack_file.dart';
import 'package:memes_manager/memes_package/model/incoming_file.dart';
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'file_picker_service.g.dart';

@riverpod
FilePickerService filePickerService(Ref ref) => FilePickerService();

/// Lets the user pick files to bring in and a place to save a backup, through
/// the system's own pickers. These need no storage permission.
class FilePickerService {
  /// Asks for memes to add. With [fromGallery] the photo picker is shown,
  /// otherwise the file browser, which also reaches sticker files.
  ///
  /// Returns nothing when the user backs out.
  Future<List<IncomingFile>> pickMemes({required bool fromGallery}) async {
    final files = await FilePicker.pickFiles(
      type: fromGallery ? FileType.media : FileType.any,
    );
    return [
      for (final file in files)
        IncomingFile(name: file.name, readAsBytes: file.readAsBytes),
    ];
  }

  /// Removes the copies the picker made of what was picked.
  Future<void> clearPicked() => FilePicker.clearTemporaryFiles();

  /// Asks for a backup and copies it into [directory], where it can be read
  /// at random. Returns `null` when the user backs out.
  Future<File?> pickBackup(Directory directory) async {
    // Any file may be picked: the system knows no type for pack files, and
    // would grey them out if asked for one.
    final picked = await FilePicker.pickFile();
    if (picked == null) return null;

    final copy = File(p.join(directory.path, 'restore.${PackFile.extension}'));
    final sink = copy.openWrite();
    try {
      await sink.addStream(picked.readAsByteStream());
    } finally {
      await sink.close();
    }
    return copy;
  }

  /// Asks where to save [backup] and writes it there under [fileName]. It is
  /// saved as plain bytes: told a type it knows, the system would add an
  /// extension of its own to the name.
  /// Returns whether it was saved.
  Future<bool> saveBackup(File backup, {required String fileName}) async {
    final saved = await FilePicker.saveFileFromStream(
      fileName: fileName,
      data: backup.openRead().map(Uint8List.fromList),
    );
    return saved != null;
  }
}
