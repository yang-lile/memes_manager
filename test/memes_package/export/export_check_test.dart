import 'package:flutter_test/flutter_test.dart';
import 'package:memes_manager/memes_package/export/export_check.dart';
import 'package:memes_manager/memes_package/export/export_target.dart';
import 'package:memes_manager/memes_package/model/media_asset.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';

const _kib = 1024;

MediaAsset _asset(
  String mimeType, {
  int? width = 512,
  int? height = 512,
  int byteSize = 50 * _kib,
}) => MediaAsset(
  relativePath: 'a',
  mimeType: mimeType,
  byteSize: byteSize,
  sha256: 'a',
  width: width,
  height: height,
);

Meme _meme(
  MemeContent content, {
  String id = 'meme',
  List<String> emojis = const ['😀'],
}) =>
    Meme(id: id, content: content, addedAt: DateTime.utc(2026), emojis: emojis);

Meme _still({
  String id = 'meme',
  String mimeType = 'image/webp',
  int? width = 512,
  int? height = 512,
  int byteSize = 50 * _kib,
  List<String> emojis = const ['😀'],
}) => _meme(
  MemeContent.image(
    asset: _asset(mimeType, width: width, height: height, byteSize: byteSize),
  ),
  id: id,
  emojis: emojis,
);

Meme _animated({
  String id = 'meme',
  String mimeType = 'image/webp',
  int? durationMs = 2000,
  int width = 512,
  int height = 512,
}) => _meme(
  MemeContent.image(
    asset: _asset(mimeType, width: width, height: height),
    animated: true,
    durationMs: durationMs,
  ),
  id: id,
);

MemePack _pack(List<Meme> memes) => MemePack(
  id: 'pack',
  name: 'pack',
  createdAt: DateTime.utc(2026),
  memes: memes,
);

List<ExportIssueKind> _kinds(List<ExportIssue> issues) => [
  for (final issue in issues) issue.kind,
];

void main() {
  group('DimensionRule', () {
    test('ExactSize takes one size only', () {
      const rule = ExactSize(512, 512);

      expect(rule.accepts(512, 512), isTrue);
      expect(rule.accepts(512, 400), isFalse);
      expect(rule.accepts(400, 512), isFalse);
    });

    test('FitSide wants one full side and nothing larger', () {
      const rule = FitSide(512);

      expect(rule.accepts(512, 512), isTrue);
      expect(rule.accepts(512, 300), isTrue);
      expect(rule.accepts(300, 512), isTrue);
      expect(rule.accepts(300, 300), isFalse);
      expect(rule.accepts(512, 600), isFalse);
      expect(rule.accepts(600, 512), isFalse);
    });

    test('WithinSize takes anything that fits, square or not', () {
      const loose = WithinSize(512, 512);
      const square = WithinSize(512, 512, square: true);

      expect(loose.accepts(100, 300), isTrue);
      expect(loose.accepts(513, 300), isFalse);
      expect(loose.accepts(300, 513), isFalse);
      expect(square.accepts(300, 300), isTrue);
      expect(square.accepts(100, 300), isFalse);
    });
  });

  group('checkMeme', () {
    test('accepts a sticker that follows the rules', () {
      for (final target in [ExportTarget.telegram, ExportTarget.whatsApp]) {
        expect(checkMeme(_still(), target), isEmpty, reason: target.name);
      }
    });

    test('reports a format the platform does not take', () {
      // Telegram takes no animated WebP, WeChat no WebP at all.
      expect(_kinds(checkMeme(_animated(), ExportTarget.telegram)), [
        ExportIssueKind.unsupportedFormat,
      ]);
      expect(_kinds(checkMeme(_still(), ExportTarget.weChat)), [
        ExportIssueKind.unsupportedFormat,
      ]);
    });

    test('reports a text meme as needing conversion', () {
      final meme = _meme(const MemeContent.text(text: r'¯\_(ツ)_/¯'));

      expect(_kinds(checkMeme(meme, ExportTarget.telegram)), [
        ExportIssueKind.unsupportedFormat,
      ]);
    });

    test('reports wrong dimensions, size and duration together', () {
      final meme = _meme(
        MemeContent.image(
          asset: _asset('image/webp', width: 400, byteSize: 600 * _kib),
          animated: true,
          durationMs: 12000,
        ),
      );

      expect(_kinds(checkMeme(meme, ExportTarget.whatsApp)), [
        ExportIssueKind.wrongDimensions,
        ExportIssueKind.fileTooLarge,
        ExportIssueKind.tooLong,
      ]);
    });

    test('applies the limit of the matching rule', () {
      // 200 KiB is fine for an animated WhatsApp sticker, not for a still.
      const size = 200 * _kib;
      final animated = _meme(
        MemeContent.image(
          asset: _asset('image/webp', byteSize: size),
          animated: true,
        ),
      );

      expect(checkMeme(animated, ExportTarget.whatsApp), isEmpty);
      expect(_kinds(checkMeme(_still(byteSize: size), ExportTarget.whatsApp)), [
        ExportIssueKind.fileTooLarge,
      ]);
    });

    test('checks video and vector stickers', () {
      final video = _meme(
        MemeContent.video(asset: _asset('video/webm'), durationMs: 4000),
      );
      final sticker = _meme(
        MemeContent.vector(
          asset: _asset('application/x-tgsticker'),
          kind: VectorKind.tgs,
          durationMs: 3000,
        ),
      );
      final drawing = _meme(
        MemeContent.vector(
          asset: _asset('image/svg+xml'),
          kind: VectorKind.svg,
        ),
      );

      expect(_kinds(checkMeme(video, ExportTarget.telegram)), [
        ExportIssueKind.tooLong,
      ]);
      expect(checkMeme(sticker, ExportTarget.telegram), isEmpty);
      expect(_kinds(checkMeme(drawing, ExportTarget.telegram)), [
        ExportIssueKind.unsupportedFormat,
      ]);
    });

    test('does not report what it cannot know', () {
      final unknown = _meme(
        MemeContent.video(asset: _asset('video/webm', width: null)),
      );

      expect(checkMeme(unknown, ExportTarget.telegram), isEmpty);
    });

    test('reports a missing emoji only where one is required', () {
      final meme = _still(
        mimeType: 'image/png',
        width: 240,
        height: 240,
        emojis: [],
      );

      expect(checkMeme(meme, ExportTarget.weChat), isEmpty);
      expect(checkMeme(_still(emojis: []), ExportTarget.telegram), [
        const ExportIssue(ExportIssueKind.missingEmoji, memeId: 'meme'),
      ]);
    });

    test('accepts more emojis than the platform keeps', () {
      final meme = _still(emojis: ['😀', '😁', '😂', '🤣']);

      expect(checkMeme(meme, ExportTarget.whatsApp), isEmpty);
    });
  });

  group('checkPack', () {
    test('accepts a pack that follows the rules', () {
      final pack = _pack([for (var i = 0; i < 3; i++) _still(id: '$i')]);

      expect(checkPack(pack, ExportTarget.whatsApp), isEmpty);
    });

    test('reports a pack that is too small or too large', () {
      final small = _pack([_still()]);
      final large = _pack([for (var i = 0; i < 31; i++) _still(id: '$i')]);

      expect(_kinds(checkPack(small, ExportTarget.whatsApp)), [
        ExportIssueKind.tooFewStickers,
      ]);
      expect(_kinds(checkPack(large, ExportTarget.whatsApp)), [
        ExportIssueKind.tooManyStickers,
      ]);
      // Discord has no pack size limit.
      expect(
        _kinds(checkPack(large, ExportTarget.discord)),
        everyElement(isNot(ExportIssueKind.tooManyStickers)),
      );
    });

    test('reports mixing still and animated where it is forbidden', () {
      final pack = _pack([
        _still(id: '1'),
        _still(id: '2'),
        _animated(id: '3'),
      ]);

      expect(_kinds(checkPack(pack, ExportTarget.whatsApp)), [
        ExportIssueKind.mixedAnimation,
      ]);
    });

    test('counts videos and animated vectors as animated', () {
      final moving = _pack([
        _meme(MemeContent.video(asset: _asset('video/webm')), id: '1'),
        _meme(
          MemeContent.vector(
            asset: _asset('application/x-tgsticker'),
            kind: VectorKind.tgs,
          ),
          id: '2',
        ),
        _animated(id: '3'),
      ]);
      final mixed = _pack([
        ...moving.memes,
        _meme(const MemeContent.text(text: 'hi'), id: '4'),
      ]);

      expect(
        _kinds(checkPack(moving, ExportTarget.whatsApp)),
        isNot(contains(ExportIssueKind.mixedAnimation)),
      );
      expect(
        _kinds(checkPack(mixed, ExportTarget.whatsApp)),
        contains(ExportIssueKind.mixedAnimation),
      );
    });

    test('allows mixing on Telegram, and names the meme at fault', () {
      final pack = _pack([_still(id: 'still'), _animated(id: 'moving')]);

      expect(checkPack(pack, ExportTarget.telegram), [
        const ExportIssue(ExportIssueKind.unsupportedFormat, memeId: 'moving'),
      ]);
    });
  });

  test('issues compare by value and describe themselves', () {
    const issue = ExportIssue(ExportIssueKind.tooLong, memeId: 'a');

    expect(issue, const ExportIssue(ExportIssueKind.tooLong, memeId: 'a'));
    expect(issue, isNot(const ExportIssue(ExportIssueKind.tooLong)));
    expect(
      issue.hashCode,
      const ExportIssue(ExportIssueKind.tooLong, memeId: 'a').hashCode,
    );
    expect(issue.toString(), 'ExportIssue(tooLong, memeId: a)');
  });

  test('every target has an id of its own', () {
    final ids = {for (final target in ExportTarget.values) target.id};

    expect(ids, hasLength(ExportTarget.values.length));
  });
}
