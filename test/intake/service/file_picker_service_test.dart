import 'dart:io';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:memes_manager/intake/service/file_picker_service.dart';
import 'package:path/path.dart' as p;

final class _PickedFile extends PlatformFile {
  new(this.name, this.bytes);

  @override
  final String name;
  final List<int> bytes;

  @override
  Uri get uri => Uri.parse('content://picked/$name');

  @override
  XFile get xFile => throw UnimplementedError();

  @override
  int? lengthSync() => bytes.length;

  @override
  Future<int?> length() async => bytes.length;

  @override
  Future<Uint8List> readAsBytes() async => Uint8List.fromList(bytes);

  @override
  Stream<Uint8List> readAsByteStream() => Stream.fromIterable([
    Uint8List.fromList(bytes.sublist(0, 1)),
    Uint8List.fromList(bytes.sublist(1)),
  ]);
}

class _FakePicker extends FilePickerPlatform {
  List<PlatformFile> picked = [];
  FileType? askedType;
  List<String>? askedExtensions;
  bool cleared = false;

  /// Where a saved file goes, or `null` when the user backs out.
  File? saveTarget;
  String? savedName;
  String? savedMimeType;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    dynamic Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    askedType = type;
    return picked;
  }

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    dynamic Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    askedType = type;
    askedExtensions = allowedExtensions;
    return picked.firstOrNull;
  }

  @override
  Future<Uri?> saveFileFromStream({
    required String fileName,
    required Stream<Uint8List> data,
    String mimeType = 'application/octet-stream',
    String? dialogTitle,
    String? initialDirectory,
    dynamic Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    savedName = fileName;
    savedMimeType = mimeType;
    final target = saveTarget;
    if (target == null) return null;
    final sink = target.openWrite();
    await sink.addStream(data);
    await sink.close();
    return target.uri;
  }

  @override
  Future<void> clearTemporaryFiles() async => cleared = true;
}

void main() {
  late _FakePicker picker;
  late Directory temp;
  late FilePickerService service;

  setUp(() async {
    final original = FilePickerPlatform.instance;
    addTearDown(() => FilePickerPlatform.instance = original);
    FilePickerPlatform.instance = picker = _FakePicker();
    temp = await Directory.systemTemp.createTemp('picker_test');
    addTearDown(() => temp.delete(recursive: true));

    final container = ProviderContainer();
    addTearDown(container.dispose);
    service = container.read(filePickerServiceProvider);
  });

  group('picking memes', () {
    test('offers what was picked, by name and content', () async {
      picker.picked = [
        _PickedFile('a.png', [1, 2, 3]),
        _PickedFile('b.gif', [4, 5]),
      ];

      final files = await service.pickMemes(fromGallery: true);

      expect([for (final file in files) file.name], ['a.png', 'b.gif']);
      expect(await files.first.readAsBytes(), [1, 2, 3]);
      expect(await files.last.readAsBytes(), [4, 5]);
    });

    test('shows the gallery or the file browser, as asked', () async {
      await service.pickMemes(fromGallery: true);
      expect(picker.askedType, FileType.media);

      await service.pickMemes(fromGallery: false);
      expect(picker.askedType, FileType.any);
    });

    test('offers nothing when the user backs out', () async {
      expect(await service.pickMemes(fromGallery: true), isEmpty);
    });

    test('can remove the copies the picker made', () async {
      await service.clearPicked();

      expect(picker.cleared, isTrue);
    });
  });

  group('picking a backup', () {
    test('copies the file that was picked to where it can be read', () async {
      picker.picked = [
        _PickedFile('memes.mmpack', [1, 2, 3, 4]),
      ];

      final backup = await service.pickBackup(temp);

      // The system knows no type for pack files, so none is asked for.
      expect(picker.askedType, FileType.any);
      expect(picker.askedExtensions, isNull);
      expect(p.dirname(backup!.path), temp.path);
      expect(backup.readAsBytesSync(), [1, 2, 3, 4]);
    });

    test('gives nothing when the user backs out', () async {
      expect(await service.pickBackup(temp), isNull);
      expect(temp.listSync(), isEmpty);
    });
  });

  group('saving a backup', () {
    late File backup;
    setUp(() {
      backup = File(p.join(temp.path, 'backup.zip'))
        ..writeAsBytesSync(List.generate(100000, (i) => i % 256));
    });

    test('writes it where the user chose, under the name given', () async {
      final target = picker.saveTarget = File(p.join(temp.path, 'saved.zip'));

      final saved = await service.saveBackup(backup, fileName: 'cats.mmpack');

      expect(saved, isTrue);
      expect(picker.savedName, 'cats.mmpack');
      // As plain bytes, or the system would add an extension of its own.
      expect(picker.savedMimeType, 'application/octet-stream');
      expect(target.readAsBytesSync(), backup.readAsBytesSync());
    });

    test('reports when the user backs out', () async {
      expect(
        await service.saveBackup(backup, fileName: 'cats.mmpack'),
        isFalse,
      );
    });
  });
}
