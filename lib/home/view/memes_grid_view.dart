import 'dart:io';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/memes_package/model/meme_model.dart';

class MemesGridView extends ConsumerWidget {
  const new({required this.memes, super.key});

  final List<MemeModel> memes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 100,
      ),
      itemCount: memes.length,
      itemBuilder: (context, index) {
        return Padding(
          padding: const EdgeInsets.all(4),
          child: Image.file(File(memes[index].filePath)),
        );
      },
    );
  }
}
