import 'dart:io';

import 'package:memes_manager/app/constant/paths.dart';
import 'package:memes_manager/work_directory/provider/app_document_directory_provider.dart';
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'work_directory_service.g.dart';

@riverpod
WorkDirectoryService workDirectoryService(Ref ref) =>
    WorkDirectoryService(ref.watch(appDocumentDirectoryProvider));

class WorkDirectoryService {
  new(this._appDocumentDir);

  final Directory _appDocumentDir;

  /// The directory holding one sub-directory per pack.
  Directory getWorkDirecory() {
    return Directory(p.join(_appDocumentDir.path, Paths.memesFolder));
  }

  /// The directory of the pack identified by [packId].
  Directory getPackDirectory(String packId) {
    return Directory(p.join(getWorkDirecory().path, packId));
  }

  /// Resolves a pack relative path, as stored in a manifest, to a file.
  File getPackFile(String packId, String relativePath) {
    return File(
      p.joinAll([
        getPackDirectory(packId).path,
        ...p.posix.split(relativePath),
      ]),
    );
  }
}
