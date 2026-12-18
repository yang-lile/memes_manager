import 'dart:io';

import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_document_directory_provider.g.dart';

/// Where the app keeps its files. It never changes while the app runs.
@Riverpod(keepAlive: true)
Directory appDocumentDirectory(Ref ref) {
  throw UnimplementedError();
}
