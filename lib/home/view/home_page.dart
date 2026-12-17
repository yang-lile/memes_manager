import 'package:flutter_hooks/flutter_hooks.dart' hide useTabController;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_hooks/material_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/riverpod/memes_packages_riverpod.dart';
import 'package:memes_manager/home/view/memes_grid_view.dart';
import 'package:memes_manager/memes_package/model/memes_package_model.dart';

class HomePage extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(getMemesPackagesRiverpodProvider);

    return switch (asyncValue) {
      AsyncData(:final value) => HomeView(memesPackages: value),
      AsyncError(:final error) => Scaffold(body: Text(error.toString())),
      AsyncLoading() => const Scaffold(
        body: Center(child: CircularProgressIndicator.adaptive()),
      ),
    };
  }
}

class HomeView extends HookWidget {
  const new({required this.memesPackages, super.key});
  final List<MemesPackageModel> memesPackages;

  @override
  Widget build(BuildContext context) {
    final tabController = useTabController(initialLength: memesPackages.length);
    return Scaffold(
      appBar: AppBar(
        title: const Text('data'),
        bottom: PreferredSize(
          preferredSize: const Size(double.infinity, kTextTabBarHeight),
          child: Row(
            children: [
              Expanded(
                child: TabBar(
                  controller: tabController,
                  tabs: [...memesPackages.map((e) => Tab(text: e.packageName))],
                ),
              ),
              // IconButton(
              //   onPressed: () {},
              //   icon: const Icon(Icons.menu),
              // ),
            ],
          ),
        ),
      ),
      body: TabBarView(
        controller: tabController,
        children: [
          for (final element in memesPackages)
            MemesGridView(memes: element.memes),
        ],
      ),
    );
  }
}
