import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/widgets/pack_cover.dart';
import 'package:memes_manager/l10n/l10n.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';

/// Where the user wants something to go.
sealed class PackChoice {
  const new();
}

/// Into a pack there already is.
final class ExistingPack extends PackChoice {
  const new(this.pack);

  final MemePack pack;
}

/// Into a pack that is yet to be made.
final class BrandNewPack extends PackChoice {
  const new();
}

/// Asks which of [packs] something should go to, or whether to a new one.
/// Returns `null` when the user backs out.
Future<PackChoice?> showChoosePackSheet(
  BuildContext context,
  List<MemePack> packs,
) => showModalBottomSheet<PackChoice>(
  context: context,
  isScrollControlled: true,
  builder: (context) {
    final l10n = context.l10n;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                l10n.choosePackTitle,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final pack in packs)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 24,
                      ),
                      leading: PackCoverView(pack: pack, size: 48),
                      title: Text(pack.name),
                      subtitle: Text(l10n.packMemeCount(pack.memes.length)),
                      onTap: () =>
                          Navigator.of(context).pop(ExistingPack(pack)),
                    ),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    leading: const SizedBox.square(
                      dimension: 48,
                      child: Icon(Icons.add),
                    ),
                    title: Text(l10n.addMemesPackageTitle),
                    onTap: () =>
                        Navigator.of(context).pop(const BrandNewPack()),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  },
);
