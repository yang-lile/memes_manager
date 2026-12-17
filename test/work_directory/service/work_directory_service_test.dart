import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memes_manager/work_directory/service/work_directory_service.dart';
import 'package:path/path.dart' as p;

void main() {
  final service = WorkDirectoryService(Directory('path'));

  test('keeps every pack under the memes directory', () {
    expect(service.getWorkDirecory().path, p.join('path', 'memes'));
    expect(
      service.getPackDirectory('pack').path,
      p.join('path', 'memes', 'pack'),
    );
  });

  test('resolves manifest paths, which always use forward slashes', () {
    expect(
      service.getPackFile('pack', 'frames/a.png').path,
      p.join('path', 'memes', 'pack', 'frames', 'a.png'),
    );
  });
}
