import 'dart:ffi' as ffi;

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated_io.dart'
    show ExternalLibrary;

import 'frb_generated/frb_generated.dart';

final class _NativeAssetLibrary implements ExternalLibrary {
  @override
  final ffi.DynamicLibrary ffiDynamicLibrary = ffi.DynamicLibrary.codeAsset(
    'package:bip85_entropy/src/frb_generated/frb_generated.io.dart',
  );

  @override
  final String debugInfo = 'Native Assets: bip85_entropy';
}

Uri? normalizeWasmUri(Uri? wasmUri) => wasmUri?.normalizePath();

Future<void> initBridge(Uri? wasmUri) async {
  await RustLib.init(externalLibrary: _NativeAssetLibrary());
}
