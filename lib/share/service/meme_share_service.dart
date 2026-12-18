import 'dart:io';

import 'package:memes_manager/memes_package/backup/pack_file.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:share_plus/share_plus.dart';

part 'meme_share_service.g.dart';

@riverpod
MemeShareService memeShareService(Ref ref) => MemeShareService();

/// Hands a meme to another app through the system share sheet.
class MemeShareService {
  new({SharePlus? share}) : _share = share ?? SharePlus.instance;

  final SharePlus _share;

  /// Shares [meme], whose file, if it has one, is [file].
  ///
  /// Returns `false` when the user closed the share sheet without choosing
  /// an app.
  Future<bool> share(Meme meme, File? file) async {
    final params = switch (meme.content) {
      TextContent(:final text) => ShareParams(text: text),
      final content => ShareParams(
        files: [
          XFile(file!.path, mimeType: _shareType(content.asset!.mimeType)),
        ],
      ),
    };
    final result = await _share.share(params);
    return result.status != ShareResultStatus.dismissed;
  }

  /// Offers [file], which holds packs, to other apps. Returns `false` when
  /// the user closed the share sheet without choosing an app.
  Future<bool> sharePackFile(File file) async {
    final result = await _share.share(
      ShareParams(files: [XFile(file.path, mimeType: PackFile.mimeType)]),
    );
    return result.status != ShareResultStatus.dismissed;
  }

  /// The type apps are told the file has. Apps pick what they accept by it,
  /// and few have heard of APNG, which any of them shows as a PNG.
  static String _shareType(String mimeType) =>
      mimeType == 'image/apng' ? 'image/png' : mimeType;
}
