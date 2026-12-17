import 'package:freezed_annotation/freezed_annotation.dart';

part 'meme_model.freezed.dart';

@freezed
abstract class MemeModel with _$MemeModel {
  const factory({required String filePath}) = _MemeModel;
}
