import 'package:memes_manager/memes_package/model/meme_pack.dart';
import 'package:memes_manager/memes_package/repository/memes_package_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'memes_packages_riverpod.g.dart';

@riverpod
Future<List<MemePack>> getMemesPackagesRiverpod(Ref ref) {
  final memesPackageRepository = ref.watch(memesPackageRepositoryProvider);
  return memesPackageRepository.getAllMemesPackage();
}
