import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The size to decode a picture of [width] × [height] at, so that it fills
/// a box of [box] logical pixels as [fit] says, on a screen of
/// [devicePixelRatio], and no larger: a big picture in a small tile would
/// otherwise be decoded whole, which is slow and takes memory.
///
/// Only one side is given, so that the picture keeps its shape: the side
/// that meets the box. `(null, null)` when the box has no size to go by.
/// Pictures smaller than that are not scaled up by the decoder.
(int?, int?) decodeSize({
  required Size box,
  required double devicePixelRatio,
  required BoxFit fit,
  int? width,
  int? height,
}) {
  if (!box.isFinite || box.isEmpty) return (null, null);
  int pixels(double logical) => (logical * devicePixelRatio).ceil();

  if (width == null || height == null || width <= 0 || height <= 0) {
    // With no shape to go by, the longer side of the box is enough either
    // way.
    return (pixels(math.max(box.width, box.height)), null);
  }
  final wider = width / height > box.width / box.height;
  // A wider picture meets the box at its sides when it is contained, and at
  // its top and bottom when it covers the box.
  final byWidth = fit == BoxFit.cover ? !wider : wider;
  return byWidth ? (pixels(box.width), null) : (null, pixels(box.height));
}
