/// The file packs travel in, between phones and between people.
///
/// It is a zip that mirrors the storage layout, so it can be opened and
/// understood without the app, under a name and a type of its own, so that
/// the system knows which app to hand it to:
///
/// ```text
/// mimetype               the type below, stored first and uncompressed
/// <pack id>/manifest.json
/// <pack id>/cat.gif
/// ```
abstract final class PackFile {
  static const extension = 'mmpack';

  static const mimeType = 'application/vnd.memes-manager.pack+zip';

  /// The entry that tells the type of the file, as in an EPUB or an ODF
  /// document: a tool that looks at the first bytes finds it there.
  static const mimeTypeEntry = 'mimetype';

  /// Whether a file called [name] may hold packs. Plain zips count, since
  /// backups made by earlier versions are just that.
  static bool hasName(String name) {
    final lower = name.toLowerCase();
    return lower.endsWith('.$extension') || lower.endsWith('.zip');
  }

  /// A file name for packs known as [title], safe on every file system.
  static String nameFor(String title) {
    final safe = title.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_').trim();
    return '${safe.isEmpty ? 'memes' : safe}.$extension';
  }
}
