import 'package:memes_manager/l10n/l10n.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:path/path.dart' as p;

/// What [meme] goes by: its title, or else its file name or its text.
String memeName(Meme meme) =>
    meme.title ??
    switch (meme.content) {
      TextContent(:final text) => text,
      final content => p.posix.basename(content.asset!.relativePath),
    };

/// A short name for the format that goes by [mimeType], such as `PNG`.
String formatName(String mimeType) => mimeType
    .split('/')
    .last
    .split('+')
    .first
    .replaceFirst(RegExp('^x-'), '')
    .toUpperCase();

/// [bytes] in the unit that reads best.
String formatByteSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// What is worth knowing about [meme] at a glance: its format, size and how
/// often it was used. Empty when there is nothing to tell.
String memeDetails(AppLocalizations l10n, Meme meme) {
  final asset = meme.content.asset;
  return [
    if (asset != null) ...[
      formatName(asset.mimeType),
      if (asset.width != null && asset.height != null)
        '${asset.width}×${asset.height}',
      formatByteSize(asset.byteSize),
    ],
    if (meme.useCount > 0) l10n.memeUseCount(meme.useCount),
  ].join(' · ');
}
