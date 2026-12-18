import 'dart:io';

import 'package:memes_manager/settings/controller/settings.dart';
import 'package:memes_manager/settings/model/app_settings.dart';

/// Settings kept in memory, so that widget tests touch no disk.
class MemorySettingsStore extends SettingsStore {
  new([this.saved = const AppSettings()]) : super(File('settings.json'));

  AppSettings saved;

  @override
  AppSettings load() => saved;

  @override
  Future<void> save(AppSettings settings) async => saved = settings;
}
