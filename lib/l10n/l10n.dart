import 'package:flutter/widgets.dart';
import 'package:memes_manager/l10n/gen/app_localizations.dart';

export 'package:memes_manager/l10n/gen/app_localizations.dart';

extension AppLocalizationsX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
