import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/app/theme/app_theme.dart';
import 'package:memes_manager/app/theme/pack_colors.dart';
import 'package:memes_manager/app/theme/system_accent.dart';
import 'package:memes_manager/home/view/home_page.dart';
import 'package:memes_manager/l10n/l10n.dart';

class App extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = ref.watch(systemAccentProvider);
    final packColor = ref.watch(themeSeedProvider).value;
    return MaterialApp(
      onGenerateTitle: (context) => context.l10n.appTitle,
      theme: buildAppTheme(
        brightness: Brightness.light,
        accent: accent,
        packColor: packColor,
      ),
      darkTheme: buildAppTheme(
        brightness: Brightness.dark,
        accent: accent,
        packColor: packColor,
      ),
      // Switching packs washes the whole app over into the colors of the
      // next one.
      themeAnimationDuration: Durations.long4,
      themeAnimationCurve: Easing.emphasizedDecelerate,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const HomePage(),
    );
  }
}
