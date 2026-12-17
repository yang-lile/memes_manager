import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:memes_manager/memes_package/model/meme_content.dart';

/// The broad family a file belongs to.
enum MediaKind { image, video, vector }

/// What [sniffMedia] learned about a file from its bytes.
class SniffedMedia {
  const new({
    required this.kind,
    required this.mimeType,
    this.width,
    this.height,
    this.animated = false,
    this.frameCount,
    this.durationMs,
    this.frameRate,
    this.vectorKind,
  });

  final MediaKind kind;
  final String mimeType;
  final int? width;
  final int? height;
  final bool animated;
  final int? frameCount;
  final int? durationMs;
  final double? frameRate;
  final VectorKind? vectorKind;
}

/// Identifies a meme file from its content.
///
/// File extensions are ignored on purpose: memes get renamed and re-shared so
/// often that a `.jpg` is regularly a GIF or a WebP in disguise.
///
/// Returns `null` when the bytes are not a supported format.
SniffedMedia? sniffMedia(Uint8List bytes) {
  try {
    return _sniffPng(bytes) ??
        _sniffGif(bytes) ??
        _sniffJpeg(bytes) ??
        _sniffWebp(bytes) ??
        _sniffIsoMedia(bytes) ??
        _sniffMatroska(bytes) ??
        _sniffTgs(bytes) ??
        _sniffText(bytes);
  } on FormatException {
    // Damaged or truncated: the header announced more than the file holds.
    return null;
  }
}

/// Reads integers out of a file, failing with a [FormatException] rather
/// than an error when the file ends early.
extension type const _Reader(Uint8List _bytes) {
  int u8(int offset) => offset < _bytes.length
      ? _bytes[offset]
      : throw const FormatException('Unexpected end of file');

  int u16(int offset, [Endian endian = Endian.big]) {
    final first = u8(offset);
    final second = u8(offset + 1);
    return endian == Endian.big ? first << 8 | second : second << 8 | first;
  }

  int u32(int offset, [Endian endian = Endian.big]) {
    final first = u16(offset, endian);
    final second = u16(offset + 2, endian);
    return endian == Endian.big ? first << 16 | second : second << 16 | first;
  }
}

bool _startsWith(Uint8List bytes, List<int> magic, [int offset = 0]) {
  if (bytes.length < offset + magic.length) return false;
  for (var i = 0; i < magic.length; i++) {
    if (bytes[offset + i] != magic[i]) return false;
  }
  return true;
}

String _ascii(Uint8List bytes, int offset, int length) =>
    String.fromCharCodes(bytes, offset, offset + length);

SniffedMedia? _sniffPng(Uint8List bytes) {
  if (!_startsWith(bytes, const [
    0x89,
    0x50,
    0x4E,
    0x47,
    0x0D,
    0x0A,
    0x1A,
    0x0A,
  ])) {
    return null;
  }
  final data = _Reader(bytes);
  int? width;
  int? height;
  int? frameCount;
  var durationMs = 0;

  // Chunks are `length, type, data, crc`. Animation chunks are declared
  // before or between the image data, so everything is in one pass.
  var offset = 8;
  while (offset + 8 <= bytes.length) {
    final length = data.u32(offset);
    final type = _ascii(bytes, offset + 4, 4);
    final body = offset + 8;
    switch (type) {
      case 'IHDR':
        width = data.u32(body);
        height = data.u32(body + 4);
      case 'acTL':
        frameCount = data.u32(body);
      case 'fcTL':
        final numerator = data.u16(body + 20);
        final denominator = data.u16(body + 22);
        // The spec reads a zero denominator as 1/100 of a second.
        durationMs +=
            (numerator * 1000 / (denominator == 0 ? 100 : denominator)).round();
    }
    if (type == 'IEND') break;
    offset = body + length + 4;
  }

  final animated = frameCount != null && frameCount > 1;
  return SniffedMedia(
    kind: MediaKind.image,
    mimeType: animated ? 'image/apng' : 'image/png',
    width: width,
    height: height,
    animated: animated,
    frameCount: animated ? frameCount : null,
    durationMs: animated ? durationMs : null,
  );
}

SniffedMedia? _sniffGif(Uint8List bytes) {
  if (!_startsWith(bytes, 'GIF87a'.codeUnits) &&
      !_startsWith(bytes, 'GIF89a'.codeUnits)) {
    return null;
  }
  final data = _Reader(bytes);
  final width = data.u16(6, Endian.little);
  final height = data.u16(8, Endian.little);

  int colorTableSize(int packed) =>
      packed & 0x80 == 0 ? 0 : 3 * (1 << ((packed & 0x07) + 1));

  int skipSubBlocks(int offset) {
    var cursor = offset;
    while (data.u8(cursor) != 0) {
      cursor += data.u8(cursor) + 1;
    }
    return cursor + 1;
  }

  var offset = 13 + colorTableSize(data.u8(10));
  var frames = 0;
  var durationMs = 0;
  // A GIF cut short still shows the frames it has, so stop at the end of the
  // data instead of rejecting the file.
  try {
    while (offset < bytes.length) {
      final block = data.u8(offset);
      if (block == 0x2C) {
        final tableSize = colorTableSize(data.u8(offset + 9));
        // Image descriptor, colour table, LZW code size, then the data.
        offset = skipSubBlocks(offset + 10 + tableSize + 1);
        // Counted last, so a frame whose data is cut off is left out.
        frames++;
      } else if (block == 0x21) {
        if (data.u8(offset + 1) == 0xF9) {
          // Delays are stored in hundredths of a second.
          durationMs += data.u16(offset + 4, Endian.little) * 10;
        }
        offset = skipSubBlocks(offset + 2);
      } else {
        break;
      }
    }
  } on FormatException {
    // Keep what was read so far.
  }

  final animated = frames > 1;
  return SniffedMedia(
    kind: MediaKind.image,
    mimeType: 'image/gif',
    width: width,
    height: height,
    animated: animated,
    frameCount: animated ? frames : null,
    durationMs: animated ? durationMs : null,
  );
}

SniffedMedia? _sniffJpeg(Uint8List bytes) {
  if (!_startsWith(bytes, const [0xFF, 0xD8, 0xFF])) return null;
  final data = _Reader(bytes);
  int? width;
  int? height;

  var offset = 2;
  while (offset + 4 <= bytes.length && bytes[offset] == 0xFF) {
    final marker = bytes[offset + 1];
    // Start-of-frame markers hold the size. C4, C8 and CC share the range
    // but mean something else.
    final isStartOfFrame =
        marker >= 0xC0 &&
        marker <= 0xCF &&
        marker != 0xC4 &&
        marker != 0xC8 &&
        marker != 0xCC;
    if (isStartOfFrame && offset + 9 <= bytes.length) {
      height = data.u16(offset + 5);
      width = data.u16(offset + 7);
      break;
    }
    offset += 2 + data.u16(offset + 2);
  }

  return SniffedMedia(
    kind: MediaKind.image,
    mimeType: 'image/jpeg',
    width: width,
    height: height,
  );
}

SniffedMedia? _sniffWebp(Uint8List bytes) {
  if (!_startsWith(bytes, 'RIFF'.codeUnits) ||
      !_startsWith(bytes, 'WEBP'.codeUnits, 8)) {
    return null;
  }
  final data = _Reader(bytes);
  int uint24(int offset) =>
      data.u8(offset) | data.u8(offset + 1) << 8 | data.u8(offset + 2) << 16;

  int? width;
  int? height;
  var animated = false;
  var frames = 0;
  var durationMs = 0;

  var offset = 12;
  while (offset + 8 <= bytes.length) {
    final type = _ascii(bytes, offset, 4);
    final length = data.u32(offset + 4, Endian.little);
    final body = offset + 8;
    switch (type) {
      case 'VP8X':
        animated = data.u8(body) & 0x02 != 0;
        width = uint24(body + 4) + 1;
        height = uint24(body + 7) + 1;
      case 'VP8 ':
        width ??= data.u16(body + 6, Endian.little) & 0x3FFF;
        height ??= data.u16(body + 8, Endian.little) & 0x3FFF;
      case 'VP8L':
        final packed = data.u32(body + 1, Endian.little);
        width ??= (packed & 0x3FFF) + 1;
        height ??= ((packed >> 14) & 0x3FFF) + 1;
      case 'ANMF':
        frames++;
        durationMs += uint24(body + 12);
    }
    // Chunks are padded to an even size.
    offset = body + length + (length.isOdd ? 1 : 0);
  }

  animated = animated && frames > 1;
  return SniffedMedia(
    kind: MediaKind.image,
    mimeType: 'image/webp',
    width: width,
    height: height,
    animated: animated,
    frameCount: animated ? frames : null,
    durationMs: animated ? durationMs : null,
  );
}

/// MP4, QuickTime, AVIF and HEIC all share the ISO base media container and
/// are told apart by the brand in the leading `ftyp` box.
SniffedMedia? _sniffIsoMedia(Uint8List bytes) {
  if (!_startsWith(bytes, 'ftyp'.codeUnits, 4) || bytes.length < 12) {
    return null;
  }
  final brand = _ascii(bytes, 8, 4);
  return switch (brand) {
    'avif' => const SniffedMedia(kind: MediaKind.image, mimeType: 'image/avif'),
    'avis' => const SniffedMedia(
      kind: MediaKind.image,
      mimeType: 'image/avif',
      animated: true,
    ),
    'heic' ||
    'heix' ||
    'mif1' => const SniffedMedia(kind: MediaKind.image, mimeType: 'image/heic'),
    'hevc' || 'hevx' || 'msf1' => const SniffedMedia(
      kind: MediaKind.image,
      mimeType: 'image/heic',
      animated: true,
    ),
    'qt  ' => const SniffedMedia(
      kind: MediaKind.video,
      mimeType: 'video/quicktime',
    ),
    _ => const SniffedMedia(kind: MediaKind.video, mimeType: 'video/mp4'),
  };
}

SniffedMedia? _sniffMatroska(Uint8List bytes) {
  if (!_startsWith(bytes, const [0x1A, 0x45, 0xDF, 0xA3])) return null;
  // WebM is a Matroska profile; the doc type sits in the first few bytes.
  final head = latin1.decode(
    Uint8List.sublistView(bytes, 0, bytes.length < 64 ? bytes.length : 64),
  );
  return SniffedMedia(
    kind: MediaKind.video,
    mimeType: head.contains('matroska') ? 'video/x-matroska' : 'video/webm',
  );
}

/// Telegram animated stickers: a gzipped Lottie document.
SniffedMedia? _sniffTgs(Uint8List bytes) {
  if (!_startsWith(bytes, const [0x1F, 0x8B])) return null;
  final lottie = _parseLottie(utf8.decode(gzip.decode(bytes)));
  if (lottie == null) return null;
  return SniffedMedia(
    kind: MediaKind.vector,
    mimeType: 'application/x-tgsticker',
    vectorKind: VectorKind.tgs,
    width: lottie.width,
    height: lottie.height,
    animated: true,
    durationMs: lottie.durationMs,
    frameRate: lottie.frameRate,
  );
}

SniffedMedia? _sniffText(Uint8List bytes) {
  final text = utf8.decode(bytes, allowMalformed: true).trimLeft();
  final start = text.startsWith('\uFEFF') ? text.substring(1) : text;

  if (start.startsWith('{')) {
    final lottie = _parseLottie(start);
    if (lottie == null) return null;
    return SniffedMedia(
      kind: MediaKind.vector,
      mimeType: 'application/json',
      vectorKind: VectorKind.lottie,
      width: lottie.width,
      height: lottie.height,
      animated: true,
      durationMs: lottie.durationMs,
      frameRate: lottie.frameRate,
    );
  }

  final head = start.length > 1024 ? start.substring(0, 1024) : start;
  final looksLikeXml =
      head.startsWith('<svg') ||
      ((head.startsWith('<?xml') ||
              head.startsWith('<!--') ||
              head.startsWith('<!DOCTYPE')) &&
          head.contains('<svg'));
  if (!looksLikeXml) return null;
  return const SniffedMedia(
    kind: MediaKind.vector,
    mimeType: 'image/svg+xml',
    vectorKind: VectorKind.svg,
  );
}

typedef _Lottie = ({
  int? width,
  int? height,
  int? durationMs,
  double? frameRate,
});

_Lottie? _parseLottie(String source) {
  final json = jsonDecode(source);
  if (json is! Map<String, Object?> || json['layers'] is! List) return null;

  num? number(String key) => switch (json[key]) {
    final num value => value,
    _ => null,
  };

  final frameRate = number('fr')?.toDouble();
  final inPoint = number('ip');
  final outPoint = number('op');
  final hasDuration =
      frameRate != null && frameRate > 0 && inPoint != null && outPoint != null;
  return (
    width: number('w')?.toInt(),
    height: number('h')?.toInt(),
    durationMs: hasDuration
        ? ((outPoint - inPoint) / frameRate * 1000).round()
        : null,
    frameRate: frameRate,
  );
}
