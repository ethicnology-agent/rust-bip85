import 'dart:ffi' as ffi;

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated_io.dart'
    show ExternalLibrary;

import 'frb_generated/frb_generated.dart';
import 'models/errors.dart';

final class _NativeAssetLibrary implements ExternalLibrary {
  @override
  final ffi.DynamicLibrary ffiDynamicLibrary = ffi.DynamicLibrary.codeAsset(
    'package:bip85_entropy/src/frb_generated/frb_generated.io.dart',
  );

  @override
  final String debugInfo = 'Native Assets: bip85_entropy';
}

Object? normalizeInitPolicy(
  Uri? wasmUri, {
  required bool allowCrossOriginWasm,
}) => null;

Future<void> initBridge(
  Uri? wasmUri, {
  required bool allowCrossOriginWasm,
}) async {
  try {
    await RustLib.init(externalLibrary: _NativeAssetLibrary());
  } on Bip85Exception {
    rethrow;
  } catch (_) {
    throw const Bip85Exception(Bip85InitFailedError());
  }
}
