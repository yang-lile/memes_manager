import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_color_utilities/material_color_utilities.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/app/logger/app_log.dart';
import 'package:memes_manager/home/riverpod/memes_packages_riverpod.dart';
import 'package:memes_manager/memes_package/model/pack_cover.dart';
import 'package:memes_manager/settings/controller/settings.dart';
import 'package:memes_manager/work_directory/service/work_directory_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'pack_colors.g.dart';

/// The color the app is built around while the pack on screen is shown:
/// the one drawn from its cover. `null` when there is no pack, the pack has
/// no picture, or the picture has no color to speak of.
///
/// When another pack comes on screen, the previous color stays until the
/// new one is known, so that the app does not flash another color between.
@riverpod
Future<Color?> themeSeed(Ref ref) async {
  final packs = await ref.watch(getMemesPackagesRiverpodProvider.future);
  final lastPackId = ref.watch(
    settingsProvider.select((settings) => settings.lastPackId),
  );
  final pack =
      packs.where((pack) => pack.id == lastPackId).firstOrNull ??
      packs.firstOrNull;
  final cover = pack?.cover;
  if (pack == null || cover == null) return null;

  final file = ref
      .watch(workDirectoryServiceProvider)
      .getPackFile(pack.id, cover.relativePath);
  return await ref.watch(imageSeedProvider(file.path).future);
}

/// The seed drawn from the picture at [path], kept for as long as the app
/// runs: pictures in a pack do not change.
///
/// A picture that cannot be read only costs the pack its colors. Its error
/// is not passed on: a failing provider is tried again and again, and the
/// app would wait for colors all that time.
@Riverpod(keepAlive: true)
Future<Color?> imageSeed(Ref ref, String path) async {
  try {
    return await seedFromImage(await File(path).readAsBytes());
  } on Object catch (error, stackTrace) {
    logger.w('No colors from $path', error: error, stackTrace: stackTrace);
    return null;
  }
}

/// The color that stands for the picture in [bytes], as Material picks one
/// for a wallpaper or an album cover, or `null` when the picture is all
/// greys or clear.
Future<Color?> seedFromImage(Uint8List bytes) async {
  // Few pixels are needed to tell the colors, and few are much faster.
  final codec = await ui.instantiateImageCodec(bytes, targetWidth: 112);
  final ui.Image image;
  try {
    image = (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
  final ByteData? data;
  try {
    data = await image.toByteData();
  } finally {
    image.dispose();
  }
  final rgba = data!.buffer.asUint8List();

  final pixels = <int>[];
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    final alpha = rgba[i + 3];
    // The clear background of a sticker is not one of its colors.
    if (alpha < 128) continue;
    pixels.add(0xFF000000 | rgba[i] << 16 | rgba[i + 1] << 8 | rgba[i + 2]);
  }
  if (pixels.isEmpty) return null;

  final quantized = await QuantizerCelebi().quantize(pixels, 128);
  const none = 0;
  final best = Score.score(
    quantized.colorToCount,
    desired: 1,
    fallbackColorARGB: none,
  ).first;
  return best == none ? null : Color(best);
}
