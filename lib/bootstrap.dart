import 'dart:async';
import 'dart:developer';

import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:memes_manager/app/logger/app_log.dart';
import 'package:memes_manager/app/theme/system_accent.dart';
import 'package:memes_manager/settings/controller/app_cache.dart';
import 'package:memes_manager/work_directory/provider/app_document_directory_provider.dart';
import 'package:path_provider/path_provider.dart';

final class AppProviderObserver extends ProviderObserver {
  const new();

  @override
  void didAddProvider(ProviderObserverContext context, Object? value) {
    logger.t('''
didAddProvider{
  provider: ${_nameOf(context)}, container: ${context.container},
  initValue: $value,
}''');
  }

  @override
  void providerDidFail(
    ProviderObserverContext context,
    Object error,
    StackTrace stackTrace,
  ) {
    logger.e('''
providerDidFail{
  provider: ${_nameOf(context)}, container: ${context.container},
  error: $error, stackTrace: $stackTrace,
}''');
  }

  @override
  void didUpdateProvider(
    ProviderObserverContext context,
    Object? previousValue,
    Object? newValue,
  ) {
    logger.t('''
didUpdateProvider{
  provider: ${_nameOf(context)}, container: ${context.container},
  previousValue: $previousValue,
  newValue: $newValue,
}''');
  }

  @override
  void didDisposeProvider(ProviderObserverContext context) {
    logger.d('''
didDisposeProvider{
  provider: ${_nameOf(context)},
  container: ${context.container},
}''');
  }

  Object _nameOf(ProviderObserverContext context) =>
      context.provider.name ?? context.provider.runtimeType;
}

Future<void> bootstrap(FutureOr<Widget> Function() builder) async {
  FlutterError.onError = (details) {
    log(details.exceptionAsString(), stackTrace: details.stack);
  };

  // Add cross-flavor configuration here
  WidgetsFlutterBinding.ensureInitialized();

  final appDocDirectory = await getApplicationDocumentsDirectory();
  final cacheDirectory = await getTemporaryDirectory();
  final accent = await readSystemAccent();

  runApp(
    ProviderScope(
      overrides: [
        appDocumentDirectoryProvider.overrideWithValue(appDocDirectory),
        cacheDirectoryProvider.overrideWithValue(cacheDirectory),
        systemAccentProvider.overrideWithValue(accent),
      ],
      child: await builder(),
    ),
  );
}
