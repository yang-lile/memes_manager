import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/widgets/decode_size.dart';

void main() {
  (int?, int?) size({
    Size box = const Size(100, 100),
    BoxFit fit = BoxFit.contain,
    int? width,
    int? height,
  }) => decodeSize(
    box: box,
    devicePixelRatio: 2.5,
    fit: fit,
    width: width,
    height: height,
  );

  test('a wide picture shown whole meets the box at its sides', () {
    expect(size(width: 400, height: 200), (250, null));
  });

  test('a tall picture shown whole meets it at its top and bottom', () {
    expect(size(width: 200, height: 400), (null, 250));
  });

  test('a picture that covers the box meets it the other way round', () {
    expect(size(fit: BoxFit.cover, width: 400, height: 200), (null, 250));
    expect(size(fit: BoxFit.cover, width: 200, height: 400), (250, null));
  });

  test('goes by the shape of the box as well', () {
    expect(size(box: const Size(200, 50), width: 300, height: 100), (
      null,
      125,
    ));
  });

  test('rounds up, so that the picture is never short of a pixel', () {
    expect(size(box: const Size(33.3, 33.3), width: 2, height: 1), (84, null));
  });

  test('takes the longer side of the box for a picture of unknown shape', () {
    expect(size(box: const Size(100, 60)), (250, null));
    expect(size(width: 100), (250, null));
    expect(size(width: 0, height: 100), (250, null));
    expect(size(width: 100, height: 0), (250, null));
  });

  test('gives nothing for a box with no size to go by', () {
    expect(size(box: const Size(double.infinity, 100)), (null, null));
    expect(size(box: Size.zero, width: 1, height: 1), (null, null));
  });
}
