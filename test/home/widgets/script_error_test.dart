import 'package:flutter_test/flutter_test.dart';
import 'package:memes_manager/home/widgets/script_error.dart';
import 'package:memes_manager/l10n/gen/app_localizations_zh.dart';
import 'package:memes_manager/memes_package/script/pack_script.dart';

void main() {
  final l10n = AppLocalizationsZh();

  test('tells where the script fails, in the words of Lua', () {
    expect(
      describeScriptError(
        l10n,
        const PackScriptException(
          PackScriptFault.failed,
          message: "unexpected symbol near '}'",
          line: 3,
        ),
      ),
      "第 3 行：unexpected symbol near '}'",
    );
  });

  test('has words of its own for every other fault', () {
    String describe(PackScriptFault fault) =>
        describeScriptError(l10n, PackScriptException(fault));

    expect(describe(PackScriptFault.tookTooLong), '脚本运行超时');
    expect(describe(PackScriptFault.tooMuchMemory), '脚本占用内存过多');
    expect(describe(PackScriptFault.notATable), '脚本要返回一个表');
    expect(describe(PackScriptFault.checkNotAFunction), 'check 要是一个函数');
    expect(describe(PackScriptFault.badAnswer), startsWith('check 只能'));
    expect(describe(PackScriptFault.failed), isEmpty);
  });
}
