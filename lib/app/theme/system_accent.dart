import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'system_accent.g.dart';

/// The accent color of the system, where it has one. It is read before the
/// app starts, so that the app never shows up in other colors first.
@riverpod
Color? systemAccent(Ref ref) => null;

const _channel = MethodChannel('top.lilua.memes_manager/system');

/// Asks the system for the accent color it drew from the wallpaper. There is
/// none before Android 12, nor on other platforms.
Future<Color?> readSystemAccent() async {
  try {
    final value = await _channel.invokeMethod<int>('accentColor');
    return value == null ? null : Color(value & 0xFFFFFFFF);
  } on MissingPluginException {
    return null;
  }
}
