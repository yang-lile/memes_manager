/// What a platform accepts as the pixel size of a sticker.
sealed class DimensionRule {
  const new();

  bool accepts(int width, int height);
}

/// The sticker must be exactly [width] by [height].
final class ExactSize extends DimensionRule {
  const new(this.width, this.height);

  final int width;
  final int height;

  @override
  bool accepts(int width, int height) =>
      width == this.width && height == this.height;
}

/// One side must be exactly [side] and the other must not exceed it.
final class FitSide extends DimensionRule {
  const new(this.side);

  final int side;

  @override
  bool accepts(int width, int height) =>
      (width == side && height <= side) || (height == side && width <= side);
}

/// The sticker must fit within [maxWidth] by [maxHeight].
final class WithinSize extends DimensionRule {
  const new(this.maxWidth, this.maxHeight, {this.square = false});

  final int maxWidth;
  final int maxHeight;

  /// Whether the sticker also has to be as wide as it is tall.
  final bool square;

  @override
  bool accepts(int width, int height) =>
      width <= maxWidth && height <= maxHeight && (!square || width == height);
}

/// One kind of file a platform accepts, with the limits it puts on it.
class MediaRule {
  const new({
    required this.mimeTypes,
    required this.dimensions,
    required this.maxBytes,
    this.animated,
    this.maxDurationMs,
  });

  final Set<String> mimeTypes;

  /// Restricts the rule to animated or to still files; `null` takes both.
  final bool? animated;
  final DimensionRule dimensions;
  final int maxBytes;
  final int? maxDurationMs;
}

/// The sticker rules of one platform.
///
/// The numbers below were checked against each platform's own documentation
/// or source code in December 2026. Platforms revise them, so they live here
/// as data, in one place.
class ExportTarget {
  const new({
    required this.id,
    required this.name,
    required this.rules,
    this.minStickers = 1,
    this.maxStickers,
    this.minEmojis = 0,
    this.maxEmojis = 0,
    this.allowsMixedAnimation = true,
  });

  final String id;
  final String name;
  final List<MediaRule> rules;

  /// How many stickers a pack may hold. No [maxStickers] means no limit.
  final int minStickers;
  final int? maxStickers;

  /// How many emojis go with each sticker. Extra ones are dropped on export,
  /// missing ones are a problem.
  final int minEmojis;
  final int maxEmojis;

  /// Whether a pack may hold both still and animated stickers.
  final bool allowsMixedAnimation;

  static const _kib = 1024;

  /// https://core.telegram.org/stickers and the Bot API `InputSticker`.
  static const telegram = ExportTarget(
    id: 'telegram',
    name: 'Telegram',
    rules: [
      MediaRule(
        mimeTypes: {'image/png', 'image/webp'},
        animated: false,
        dimensions: FitSide(512),
        maxBytes: 512 * _kib,
      ),
      MediaRule(
        mimeTypes: {'application/x-tgsticker'},
        dimensions: ExactSize(512, 512),
        maxBytes: 64 * _kib,
        maxDurationMs: 3000,
      ),
      MediaRule(
        mimeTypes: {'video/webm'},
        dimensions: FitSide(512),
        maxBytes: 256 * _kib,
        maxDurationMs: 3000,
      ),
    ],
    maxStickers: 120,
    minEmojis: 1,
    maxEmojis: 20,
  );

  /// https://github.com/WhatsApp/stickers
  static const whatsApp = ExportTarget(
    id: 'whatsapp',
    name: 'WhatsApp',
    rules: [
      MediaRule(
        mimeTypes: {'image/webp'},
        animated: false,
        dimensions: ExactSize(512, 512),
        maxBytes: 100 * _kib,
      ),
      MediaRule(
        mimeTypes: {'image/webp'},
        animated: true,
        dimensions: ExactSize(512, 512),
        maxBytes: 500 * _kib,
        maxDurationMs: 10000,
      ),
    ],
    minStickers: 3,
    maxStickers: 30,
    minEmojis: 1,
    maxEmojis: 3,
    allowsMixedAnimation: false,
  );

  /// The sticker creator in https://github.com/signalapp/Signal-Desktop.
  ///
  /// The three second limit comes from Signal's support page, the creator
  /// itself does not enforce it.
  static const signal = ExportTarget(
    id: 'signal',
    name: 'Signal',
    rules: [
      MediaRule(
        mimeTypes: {'image/png', 'image/webp'},
        animated: false,
        dimensions: WithinSize(512, 512),
        maxBytes: 300 * _kib,
      ),
      MediaRule(
        mimeTypes: {'image/apng'},
        dimensions: WithinSize(512, 512, square: true),
        maxBytes: 300 * _kib,
        maxDurationMs: 3000,
      ),
    ],
    maxStickers: 200,
    minEmojis: 1,
    maxEmojis: 1,
  );

  /// 微信表情开放平台制作规范, https://sticker.weixin.qq.com.
  ///
  /// These are the rules for published sticker albums. WeChat documents no
  /// limits for stickers a user adds by hand.
  static const weChat = ExportTarget(
    id: 'wechat',
    name: '微信',
    rules: [
      MediaRule(
        mimeTypes: {'image/png', 'image/jpeg', 'image/gif'},
        animated: false,
        dimensions: ExactSize(240, 240),
        maxBytes: 500 * _kib,
      ),
      MediaRule(
        mimeTypes: {'image/gif'},
        animated: true,
        dimensions: ExactSize(240, 240),
        maxBytes: 500 * _kib,
      ),
    ],
    minStickers: 8,
    maxStickers: 24,
    allowsMixedAnimation: false,
  );

  /// https://docs.discord.com/developers/resources/sticker
  ///
  /// Discord has no user made packs, only stickers that belong to a server.
  static const discord = ExportTarget(
    id: 'discord',
    name: 'Discord',
    rules: [
      MediaRule(
        mimeTypes: {'image/png'},
        animated: false,
        dimensions: ExactSize(320, 320),
        maxBytes: 512 * _kib,
      ),
      MediaRule(
        mimeTypes: {'image/apng', 'image/gif'},
        dimensions: ExactSize(320, 320),
        maxBytes: 512 * _kib,
        maxDurationMs: 5000,
      ),
    ],
    minEmojis: 1,
    maxEmojis: 1,
  );

  static const List<ExportTarget> values = [
    telegram,
    whatsApp,
    signal,
    weChat,
    discord,
  ];
}
