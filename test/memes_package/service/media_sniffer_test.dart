import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/service/media_sniffer.dart';

import '../../helpers/media_fixtures.dart';

void main() {
  group('sniffMedia', () {
    test('reads a static PNG', () {
      final media = sniffMedia(png())!;

      expect(media.kind, MediaKind.image);
      expect(media.mimeType, 'image/png');
      expect((media.width, media.height), (512, 256));
      expect(media.animated, isFalse);
      expect(media.frameCount, isNull);
      expect(media.durationMs, isNull);
    });

    test('reads an animated PNG', () {
      // 1/10 s, then 5/0 which the spec reads as 5/100 s.
      final media = sniffMedia(png(frameDelays: [(1, 10), (5, 0)]))!;

      expect(media.mimeType, 'image/apng');
      expect(media.animated, isTrue);
      expect(media.frameCount, 2);
      expect(media.durationMs, 150);
    });

    test('treats a single frame APNG as a static image', () {
      final media = sniffMedia(png(frameDelays: [(1, 10)]))!;

      expect(media.mimeType, 'image/png');
      expect(media.animated, isFalse);
    });

    test('reads a static GIF', () {
      final media = sniffMedia(gif())!;

      expect(media.mimeType, 'image/gif');
      expect((media.width, media.height), (320, 240));
      expect(media.animated, isFalse);
      expect(media.durationMs, isNull);
    });

    test('reads an animated GIF', () {
      final media = sniffMedia(gif(frameDelays: [10, 20, 30]))!;

      expect(media.animated, isTrue);
      expect(media.frameCount, 3);
      expect(media.durationMs, 600);
    });

    test('keeps the frames of a GIF that was cut short', () {
      final whole = gif(frameDelays: [10, 10, 10], withTrailer: false);
      final cut = Uint8List.sublistView(whole, 0, whole.length - 3);

      final media = sniffMedia(cut)!;

      expect(media.frameCount, 2);
    });

    test('stops at data that is not a GIF block', () {
      final media = sniffMedia(
        Uint8List.fromList([...gif(withTrailer: false), 0x00, 0x2C]),
      )!;

      expect(media.animated, isFalse);
    });

    test('reads a JPEG', () {
      final media = sniffMedia(jpeg())!;

      expect(media.mimeType, 'image/jpeg');
      expect((media.width, media.height), (640, 480));
    });

    test('accepts a JPEG without a frame header', () {
      final media = sniffMedia(jpeg(withFrame: false))!;

      expect(media.mimeType, 'image/jpeg');
      expect(media.width, isNull);
    });

    test('reads lossy, lossless and extended WebP', () {
      for (final bytes in [
        webpLossy(width: 400, height: 300),
        webpLossless(width: 400, height: 300),
        webpExtended(width: 400, height: 300),
      ]) {
        final media = sniffMedia(bytes)!;

        expect(media.mimeType, 'image/webp');
        expect((media.width, media.height), (400, 300));
        expect(media.animated, isFalse);
      }
    });

    test('reads an animated WebP', () {
      final media = sniffMedia(webpExtended(frameDurations: [100, 250]))!;

      expect(media.animated, isTrue);
      expect(media.frameCount, 2);
      expect(media.durationMs, 350);
    });

    test('tells ISO media apart by brand', () {
      final expected = {
        'avif': (MediaKind.image, 'image/avif', false),
        'avis': (MediaKind.image, 'image/avif', true),
        'heic': (MediaKind.image, 'image/heic', false),
        'hevc': (MediaKind.image, 'image/heic', true),
        'qt  ': (MediaKind.video, 'video/quicktime', false),
        'isom': (MediaKind.video, 'video/mp4', false),
      };

      for (final MapEntry(key: brand, value: (kind, mimeType, animated))
          in expected.entries) {
        final media = sniffMedia(isoMedia(brand))!;

        expect(media.kind, kind, reason: brand);
        expect(media.mimeType, mimeType, reason: brand);
        expect(media.animated, animated, reason: brand);
      }
    });

    test('tells WebM from Matroska', () {
      expect(sniffMedia(matroska('webm'))!.mimeType, 'video/webm');
      expect(sniffMedia(matroska('matroska'))!.mimeType, 'video/x-matroska');
      expect(sniffMedia(matroska('webm'))!.kind, MediaKind.video);
    });

    test('reads a Telegram animated sticker', () {
      final media = sniffMedia(tgs())!;

      expect(media.kind, MediaKind.vector);
      expect(media.vectorKind, VectorKind.tgs);
      expect(media.mimeType, 'application/x-tgsticker');
      expect((media.width, media.height), (512, 512));
      expect(media.frameRate, 60);
      expect(media.durationMs, 3000);
    });

    test('reads a Lottie document', () {
      final media = sniffMedia(lottie())!;

      expect(media.vectorKind, VectorKind.lottie);
      expect(media.mimeType, 'application/json');
      expect(media.durationMs, 3000);
    });

    test('tolerates a Lottie document with missing or odd fields', () {
      final media = sniffMedia(
        lottie(lottieDocument(frameRate: null, width: 'wide')),
      )!;

      expect(media.width, isNull);
      expect(media.durationMs, isNull);
      expect(media.frameRate, isNull);
    });

    test('reads SVG documents', () {
      for (final source in [
        '<svg xmlns="http://www.w3.org/2000/svg"/>',
        '\uFEFF  <?xml version="1.0"?>\n<svg/>',
        '<!-- made by hand --><svg/>',
      ]) {
        final media = sniffMedia(text(source))!;

        expect(media.vectorKind, VectorKind.svg, reason: source);
        expect(media.mimeType, 'image/svg+xml');
      }
    });

    test('rejects what it does not know', () {
      for (final bytes in [
        Uint8List(0),
        text('just some notes'),
        text('<?xml version="1.0"?><html/>'),
        text('{"name": "not a lottie"}'),
        text('{ this is not json'),
        text('[1, 2, 3]'),
        // A gzip that is not a sticker, and one that is not even a gzip.
        Uint8List.fromList(gzip.encode(text('{"a": 1}'))),
        Uint8List.fromList([0x1F, 0x8B, 0x00, 0x01]),
      ]) {
        expect(sniffMedia(bytes), isNull);
      }
    });

    test('rejects a file cut inside its header', () {
      final cut = Uint8List.sublistView(png(), 0, 20);

      expect(sniffMedia(cut), isNull);
    });
  });
}
