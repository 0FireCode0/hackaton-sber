import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';

void main(List<String> args) async {
  await build(args, (input, output) async {
    if (!input.config.buildCodeAssets) return;
    await CBuilder.library(
      name: 'dotwar_geometry',
      assetName: 'dotwar_geometry.dart',
      sources: ['src/geometry.cpp'],
      language: Language.cpp,
      std: 'c++17',
      cppLinkStdLib: input.config.code.targetOS == OS.android
          ? 'c++_static'
          : null,
    ).run(input: input, output: output);
    output.dependencies.add(input.packageRoot.resolve('../../main.cpp'));
  });
}
