import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Builders for the smallest files each format parser accepts.

List<int> _u16be(int v) => [v >> 8 & 0xFF, v & 0xFF];
List<int> _u32be(int v) => [..._u16be(v >> 16), ..._u16be(v & 0xFFFF)];
List<int> _u16le(int v) => [v & 0xFF, v >> 8 & 0xFF];
List<int> _u24le(int v) => [v & 0xFF, v >> 8 & 0xFF, v >> 16 & 0xFF];
List<int> _u32le(int v) => [..._u16le(v & 0xFFFF), ..._u16le(v >> 16)];

const pngSignature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

List<int> _pngChunk(String type, List<int> data) => [
  ..._u32be(data.length),
  ...type.codeUnits,
  ...data,
  0, 0, 0, 0, // CRC, which the sniffer does not check.
];

/// A PNG, animated when [frameDelays] holds `(numerator, denominator)` pairs.
Uint8List png({
  int width = 512,
  int height = 256,
  List<(int, int)> frameDelays = const [],
}) {
  return Uint8List.fromList([
    ...pngSignature,
    ..._pngChunk('IHDR', [..._u32be(width), ..._u32be(height), 8, 6, 0, 0, 0]),
    if (frameDelays.isNotEmpty)
      ..._pngChunk('acTL', [..._u32be(frameDelays.length), ..._u32be(0)]),
    for (final (numerator, denominator) in frameDelays)
      ..._pngChunk('fcTL', [
        ...List.filled(20, 0),
        ..._u16be(numerator),
        ..._u16be(denominator),
        0,
        0,
      ]),
    ..._pngChunk('IDAT', [0]),
    ..._pngChunk('IEND', []),
  ]);
}

/// A GIF with one frame per entry of [frameDelays], in hundredths of a second.
Uint8List gif({
  int width = 320,
  int height = 240,
  List<int> frameDelays = const [0],
  bool withTrailer = true,
}) {
  return Uint8List.fromList([
    ...'GIF89a'.codeUnits,
    ..._u16le(width),
    ..._u16le(height),
    0x80, 0, 0, // A two colour global table follows.
    ...List.filled(6, 0),
    // Looping extension, which the sniffer has to step over.
    0x21, 0xFF, 0x0B, ...'NETSCAPE2.0'.codeUnits, 0x03, 0x01, 0, 0, 0,
    for (final delay in frameDelays) ...[
      0x21,
      0xF9,
      0x04,
      0,
      ..._u16le(delay),
      0,
      0,
      0x2C,
      0,
      0,
      0,
      0,
      ..._u16le(width),
      ..._u16le(height),
      0,
      0x02,
      0x01,
      0x00,
      0x00,
    ],
    if (withTrailer) 0x3B,
  ]);
}

Uint8List jpeg({int width = 640, int height = 480, bool withFrame = true}) {
  return Uint8List.fromList([
    0xFF, 0xD8,
    0xFF, 0xE0, 0x00, 0x04, 0, 0, // APP0, skipped.
    if (withFrame) ...[
      0xFF,
      0xC0,
      0x00,
      0x11,
      0x08,
      ..._u16be(height),
      ..._u16be(width),
      ...List.filled(10, 0),
    ],
  ]);
}

List<int> _riffChunk(String type, List<int> data) => [
  ...type.codeUnits,
  ..._u32le(data.length),
  ...data,
  if (data.length.isOdd) 0,
];

Uint8List _webp(List<int> chunks) => Uint8List.fromList([
  ...'RIFF'.codeUnits,
  ..._u32le(chunks.length + 4),
  ...'WEBP'.codeUnits,
  ...chunks,
]);

Uint8List webpLossy({int width = 512, int height = 512}) => _webp(
  _riffChunk('VP8 ', [
    0,
    0,
    0,
    0x9D,
    0x01,
    0x2A,
    ..._u16le(width),
    ..._u16le(height),
  ]),
);

Uint8List webpLossless({int width = 512, int height = 512}) => _webp(
  _riffChunk('VP8L', [0x2F, ..._u32le((width - 1) | (height - 1) << 14)]),
);

/// An extended WebP, animated when [frameDurations] (milliseconds) is set.
Uint8List webpExtended({
  int width = 512,
  int height = 512,
  List<int> frameDurations = const [],
}) => _webp([
  ..._riffChunk('VP8X', [
    if (frameDurations.isEmpty) 0 else 0x02,
    0,
    0,
    0,
    ..._u24le(width - 1),
    ..._u24le(height - 1),
  ]),
  for (final duration in frameDurations)
    // 17 bytes, so that the odd-size padding is exercised too.
    ..._riffChunk('ANMF', [...List.filled(12, 0), ..._u24le(duration), 0, 0]),
]);

Uint8List isoMedia(String brand) => Uint8List.fromList([
  0,
  0,
  0,
  0x18,
  ...'ftyp'.codeUnits,
  ...brand.codeUnits,
  0,
  0,
  0,
  0,
]);

Uint8List matroska(String docType) => Uint8List.fromList([
  0x1A,
  0x45,
  0xDF,
  0xA3,
  0x42,
  0x82,
  ...docType.codeUnits,
]);

Map<String, Object?> lottieDocument({
  Object? frameRate = 60,
  Object? width = 512,
}) => {
  'v': '5.5.2',
  'fr': ?frameRate,
  'ip': 0,
  'op': 180,
  'w': ?width,
  'h': 512,
  'layers': <Object?>[],
};

Uint8List text(String value) => Uint8List.fromList(utf8.encode(value));

Uint8List lottie([Map<String, Object?>? document]) =>
    text(jsonEncode(document ?? lottieDocument()));

Uint8List tgs([Map<String, Object?>? document]) =>
    Uint8List.fromList(gzip.encode(lottie(document)));
