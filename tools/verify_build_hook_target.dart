import 'dart:convert';
import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';

Future<void> main(List<String> args) async {
  if (args.length != 2 && args.length != 3) {
    throw ArgumentError(
      'Usage: verify_build_hook_target.dart '
      '<rust-target> <output-dir> [ndk-dir]',
    );
  }
  final [target, outputPath, ...extra] = args;
  final androidTarget = switch (target) {
    'aarch64-linux-android' => (Architecture.arm64, target, 'AArch64', true),
    'armv7-linux-androideabi' => (
      Architecture.arm,
      'armv7a-linux-androideabi',
      'ARM',
      false,
    ),
    'x86_64-linux-android' => (
      Architecture.x64,
      target,
      'Advanced Micro Devices X86-64',
      true,
    ),
    _ => null,
  };
  final sdk = switch (target) {
    'aarch64-apple-ios' => IOSSdk.iPhoneOS,
    'aarch64-apple-ios-sim' => IOSSdk.iPhoneSimulator,
    _ => null,
  };
  final android = androidTarget != null;
  if (android
      ? !Platform.isLinux || extra.length != 1
      : sdk == null || !Platform.isMacOS || extra.isNotEmpty) {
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
        targetArchitecture: androidTarget?.$1 ?? Architecture.arm64,
        targetOS: android ? OS.android : OS.iOS,
        linkModePreference: LinkModePreference.dynamic,
        android: android ? AndroidCodeConfig(targetNdkApi: 35) : null,
        iOS: sdk == null
            ? null
            : IOSCodeConfig(
                targetSdk: sdk,
                deploymentVersion: AppleVersion(13),
              ),
        cCompiler: androidTarget == null
            ? null
            : _androidCompiler(extra.single, androidTarget.$2),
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
  final simulator = sdk == IOSSdk.iPhoneSimulator;
  if (sdk != null) {
    environment['SDKROOT'] = await _run('xcrun', [
      '--sdk',
      simulator ? 'iphonesimulator' : 'iphoneos',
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
  if (androidTarget case (_, _, final machine, final is64Bit)) {
    final elfClass = is64Bit ? 'ELF64' : 'ELF32';
    final header = await _run('readelf', ['-h', path]);
    if (!RegExp('Class: +$elfClass').hasMatch(header) ||
        !RegExp(r'Type:\s+DYN\b').hasMatch(header) ||
        !RegExp(
          'Machine: +${RegExp.escape(machine)}'
          r' *$',
          multiLine: true,
        ).hasMatch(header)) {
      throw StateError('Not a $machine $elfClass shared library:\n$header');
    }
    final sections = await _run('readelf', ['-SW', path]);
    if (!RegExp(r'\s\.note\.android\.ident\s+NOTE\b').hasMatch(sections)) {
      throw StateError('Missing the Android NDK ELF note: $path');
    }
    final symbols = await _run('readelf', ['--dyn-syms', '--wide', path]);
    final exportedHash = RegExp(
      r'\bFUNC\s+GLOBAL\s+DEFAULT\s+\d+\s+frb_get_rust_content_hash\s*$',
      multiLine: true,
    );
    if (!exportedHash.hasMatch(symbols)) {
      throw StateError('Missing the exported FRB content hash: $path');
    }
    if (is64Bit) {
      final headers = await _run('readelf', ['-lW', path]);
      final loads = RegExp(
        r'^\s*LOAD\s+[^\r\n]+',
        multiLine: true,
      ).allMatches(headers).map((match) => match[0] ?? '');
      if (loads.isEmpty ||
          loads.any((line) => !RegExp(r'\s0x4000\s*$').hasMatch(line))) {
        throw StateError(
          'Expected 16 KiB alignment for every LOAD segment:\n$headers',
        );
      }
    }
  } else {
    final architecture = await _run('xcrun', ['lipo', '-archs', path]);
    final build = await _run('xcrun', ['vtool', '-show-build', path]);
    final platform = simulator ? 'IOSSIMULATOR' : 'IOS';
    if (architecture != 'arm64' ||
        !RegExp(
          r'platform\s+'
          '$platform'
          r'\b',
        ).hasMatch(build)) {
      throw StateError('Not an arm64 $platform library:\n$build');
    }
  }

  stdout.writeln('Verified $target code asset: $path');
}

CCompilerConfig _androidCompiler(String ndkPath, String clangTarget) {
  final bin = Directory(ndkPath).absolute.uri
      .resolve('toolchains/llvm/prebuilt/linux-x86_64/bin/');
  return CCompilerConfig(
    compiler: bin.resolve('${clangTarget}35-clang'),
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
