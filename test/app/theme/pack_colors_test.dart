import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_color_utilities/material_color_utilities.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/app/theme/pack_colors.dart';
import 'package:memes_manager/home/riverpod/memes_packages_riverpod.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';
import 'package:memes_manager/settings/controller/settings.dart';
import 'package:memes_manager/settings/model/app_settings.dart';
import 'package:memes_manager/work_directory/provider/app_document_directory_provider.dart';
import 'package:path/path.dart' as p;

import '../../helpers/helpers.dart';

/// A PNG of [size] × [size], cleared, with [paint] drawn on it.
Future<List<int>> picture(
  void Function(Canvas canvas, double size) paint, {
  double size = 40,
}) async {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder), size);
  final image = await recorder.endRecording().toImage(
    size.toInt(),
    size.toInt(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

Future<List<int>> filled(Color color) => picture(
  (canvas, size) =>
      canvas.drawRect(Rect.fromLTWH(0, 0, size, size), Paint()..color = color),
);

/// The hue of [color], in degrees.
double hueOf(Color color) => Hct.fromInt(color.toARGB32()).hue;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the color of a picture', () {
    test('is its main color', () async {
      final red = await seedFromImage(
        Uint8List.fromList(await filled(const Color(0xFFE53935))),
      );
      final blue = await seedFromImage(
        Uint8List.fromList(await filled(const Color(0xFF1E88E5))),
      );

      expect(hueOf(red!), closeTo(hueOf(const Color(0xFFE53935)), 5));
      expect(hueOf(blue!), closeTo(hueOf(const Color(0xFF1E88E5)), 5));
    });

    test('leaves out the clear background of a sticker', () async {
      final sticker = await picture(
        (canvas, size) => canvas.drawCircle(
          Offset(size / 2, size / 2),
          size / 4,
          Paint()..color = const Color(0xFF43A047),
        ),
      );

      final seed = await seedFromImage(Uint8List.fromList(sticker));

      expect(hueOf(seed!), closeTo(hueOf(const Color(0xFF43A047)), 5));
    });

    test('is none for a picture of greys, or of nothing', () async {
      final grey = await filled(const Color(0xFF808080));
      final clear = await picture((canvas, size) {});

      expect(await seedFromImage(Uint8List.fromList(grey)), isNull);
      expect(await seedFromImage(Uint8List.fromList(clear)), isNull);
    });
  });

  group('the colors of the app', () {
    late Directory root;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('pack_colors_test');
      addTearDown(() => root.delete(recursive: true));
    });

    /// Writes the pictures of [pack] in [colors], one per meme.
    Future<void> paintPack(MemePack pack, List<Color> colors) async {
      for (final (meme, color) in [
        for (var i = 0; i < pack.memes.length; i++) (pack.memes[i], colors[i]),
      ]) {
        final file = File(
          p.join(root.path, 'memes', pack.id, meme.content.asset!.relativePath),
        );
        await file.create(recursive: true);
        await file.writeAsBytes(await filled(color));
      }
    }

    Future<Color?> seedFor(List<MemePack> packs, {String? lastPackId}) async {
      final container = ProviderContainer(
        overrides: [
          appDocumentDirectoryProvider.overrideWithValue(root),
          settingsStoreProvider.overrideWithValue(
            MemorySettingsStore(AppSettings(lastPackId: lastPackId)),
          ),
          getMemesPackagesRiverpodProvider.overrideWith((ref) => packs),
        ],
      );
      addTearDown(container.dispose);
      return await container.read(themeSeedProvider.future);
    }

    const red = Color(0xFFE53935);
    const blue = Color(0xFF1E88E5);
    final cats = imagePack('cats', 2);
    final dogs = imagePack('dogs', 1);

    test('come from the cover of the pack on screen', () async {
      await paintPack(cats, [red, blue]);
      await paintPack(dogs, [blue]);

      final seed = await seedFor([cats, dogs], lastPackId: dogs.id);

      expect(hueOf(seed!), closeTo(hueOf(blue), 5));
    });

    test('come from the first pack when none was on screen', () async {
      await paintPack(cats, [red, blue]);
      await paintPack(dogs, [blue]);

      expect(hueOf((await seedFor([cats, dogs]))!), closeTo(hueOf(red), 5));
      expect(
        hueOf((await seedFor([cats, dogs], lastPackId: 'gone'))!),
        closeTo(hueOf(red), 5),
      );
    });

    test('are left to the system without a picture to go by', () async {
      expect(await seedFor([]), isNull);
      expect(await seedFor([imagePack('empty', 0)]), isNull);
    });

    test('are left to the system when the picture is missing', () async {
      expect(await seedFor([cats]), isNull);
    });

    test('are left to the system when the picture cannot be read', () async {
      final broken = File(p.join(root.path, 'memes', cats.id, 'cats-1.png'));
      await broken.create(recursive: true);
      await broken.writeAsString('not a picture');

      expect(await seedFor([cats]), isNull);
    });
  });
}
