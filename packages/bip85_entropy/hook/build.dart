import 'dart:io';

import 'package:flutter_rust_bridge_hooks/flutter_rust_bridge_hooks.dart';

void main(List<String> args) async {
  await build(args, (input, output) async {
    final workspace =
        Directory.fromUri(input.packageRoot.resolve('rust/')).existsSync()
        ? 'rust/'
        : '../../';
    final cratePath = '${workspace}crates/bip85-ffi';
    for (final file in [
      '${workspace}Cargo.toml',
      '${workspace}Cargo.lock',
      '${workspace}rust-toolchain.toml',
      '${workspace}crates/bip85/Cargo.toml',
      '$cratePath/Cargo.toml',
      '$cratePath/rust-toolchain.toml',
    ]) {
      final path = input.packageRoot.resolve(file);
      if (!File.fromUri(path).existsSync()) {
        throw StateError('Incomplete BIP85 Rust source workspace: $file');
      }
      output.dependencies.add(path);
    }
    await FlutterRustBridgeNativeAssetsBuilder(
      assetName: 'src/frb_generated/frb_generated.io.dart',
      cratePath: cratePath,
      extraCargoBuildArgs: const ['--locked'],
      extraCargoEnvironmentVariables: const {'RUSTUP_AUTO_INSTALL': '0'},
    ).run(input: input, output: output);
  });
}
