import 'dart:convert';
import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';

Future<void> main(List<String> args) async {
  if (args.length != 2 && args.length != 3) {
    throw ArgumentError(
      'Usage: verify_build_hook_target.dart '
      '<aarch64-linux-android|aarch64-apple-ios-sim> <output-dir> [ndk-dir]',
    );
  }
  final [target, outputPath, ...extra] = args;
  final android = target == 'aarch64-linux-android';
  if (android
      ? !Platform.isLinux || extra.length != 1
      : target != 'aarch64-apple-ios-sim' ||
            !Platform.isMacOS ||
            extra.isNotEmpty) {
    throw ArgumentError('Invalid target, host or NDK argument: $target');
  }

  final package = Platform.script.resolve('../packages/bip85_entropy/');
  final scratch = await Directory(outputPath).absolute.create(recursive: true);
  final shared = await Directory.fromUri(scratch.uri.resolve('shared/'))
      .create();
  final outputFile = scratch.uri.resolve('output.json');
  final input = BuildInputBuilder()
    ..setupShared(
      packageRoot: package,
      packageName: 'bip85_entropy',
      outputDirectoryShared: shared.uri,
      outputFile: outputFile,
    )
    ..setupBuildInput()
    ..addExtension(
      CodeAssetExtension(
        targetArchitecture: Architecture.arm64,
        targetOS: android ? OS.android : OS.iOS,
        linkModePreference: LinkModePreference.dynamic,
        android: android ? AndroidCodeConfig(targetNdkApi: 35) : null,
        iOS: android
            ? null
            : IOSCodeConfig(
                targetSdk: IOSSdk.iPhoneSimulator,
                deploymentVersion: AppleVersion(13),
              ),
        cCompiler: android ? _androidCompiler(extra.single) : null,
      ),
    );
  input.config.setupBuild(linkingEnabled: false);
  final inputFile = File.fromUri(scratch.uri.resolve('input.json'));
  await inputFile.writeAsString(jsonEncode(input.json));

  // The Rust hook logs its whole environment at CONFIG level. Pass only the
  // variables needed to locate tools and caches, never CI or shell credentials.
  final environment = <String, String>{
    for (final key in [
      'PATH',
      'HOME',
      'CARGO_HOME',
      'RUSTUP_HOME',
      'DEVELOPER_DIR',
      'TMPDIR',
    ])
      if (Platform.environment[key] case final value?) key: value,
    'RUSTUP_AUTO_INSTALL': '0',
  };
  if (!android) {
    const simulator = ['--sdk', 'iphonesimulator'];
    environment['SDKROOT'] = await _run('xcrun', [
      ...simulator,
      '--show-sdk-path',
    ]);
    environment['IPHONEOS_DEPLOYMENT_TARGET'] = '13.0';
  }
  await _run(
    Platform.resolvedExecutable,
    [
      '--packages=${package.resolve('.dart_tool/package_config.json').toFilePath()}',
      package.resolve('hook/build.dart').toFilePath(),
      '--config=${inputFile.path}',
    ],
    cwd: package.toFilePath(),
    environment: environment,
  );

  final output = BuildOutput(
    jsonDecode(await File.fromUri(outputFile).readAsString())
        as Map<String, Object?>,
  );
  final asset = output.assets.code.single;
  final file = asset.file;
  if (asset.id !=
          'package:bip85_entropy/src/frb_generated/frb_generated.io.dart' ||
      asset.linkMode is! DynamicLoadingBundled ||
      file == null ||
      file.pathSegments.last !=
          (android ? 'libbip85_ffi.so' : 'libbip85_ffi.dylib') ||
      !await File.fromUri(file).exists()) {
    throw StateError('Missing the expected bundled BIP85 code asset');
  }
  final path = file.toFilePath();
  if (android) {
    final header = await _run('readelf', ['-h', path]);
    if (!RegExp(r'Class:\s+ELF64').hasMatch(header) ||
        !RegExp(r'Type:\s+DYN\b').hasMatch(header) ||
        !RegExp(r'Machine:\s+AArch64').hasMatch(header)) {
      throw StateError('Not an AArch64 ELF64 shared library:\n$header');
    }
  } else {
    final architecture = await _run('xcrun', ['lipo', '-archs', path]);
    final platform = await _run('xcrun', ['vtool', '-show-build', path]);
    if (architecture != 'arm64' ||
        !RegExp(r'platform\s+IOSSIMULATOR\b').hasMatch(platform)) {
      throw StateError('Not an arm64 iOS simulator library:\n$platform');
    }
  }
  stdout.writeln('Verified $target code asset: $path');
}

CCompilerConfig _androidCompiler(String ndkPath) {
  final bin = Directory(ndkPath).absolute.uri
      .resolve('toolchains/llvm/prebuilt/linux-x86_64/bin/');
  return CCompilerConfig(
    compiler: bin.resolve('aarch64-linux-android35-clang'),
    archiver: bin.resolve('llvm-ar'),
    linker: bin.resolve('ld.lld'),
  );
}

Future<String> _run(
  String executable,
  List<String> args, {
  String? cwd,
  Map<String, String>? environment,
}) async {
  final result = await Process.run(
    executable,
    args,
    workingDirectory: cwd,
    environment: environment,
    includeParentEnvironment: environment == null,
  );
  if (result.exitCode != 0) {
    throw ProcessException(
      executable,
      args,
      '${result.stdout}\n${result.stderr}',
      result.exitCode,
    );
  }
  return (result.stdout as String).trim();
}
