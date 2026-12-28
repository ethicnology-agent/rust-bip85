import 'dart:js_interop';

import 'package:bip85_entropy/bip85_entropy.dart';
import 'package:web/web.dart' as web;

import 'support/bip85_vectors.dart';

@JS()
external int bip85SmokeWasmRequests();

@JS()
external bool bip85SmokeOtherGlobalUnchanged();

Future<void> main() async {
  checkNotInitialized();
  try {
    await Bip85.init(wasmUri: Uri.parse('./invalid.wasm'));
    throw StateError('Expected invalid Wasm URI to fail initialization');
  } on ArgumentError {
    checkNotInitialized();
  }
  try {
    await Bip85.init(wasmUri: Uri.parse('./missing_bg.wasm'));
  } on StateError {
    checkNotInitialized();
  }
  if (web.document.querySelectorAll(r'script[src$="/missing.js"]').length !=
      0) {
    throw StateError('Failed glue script was not removed');
  }
  final uri = Uri.parse('./bip85_ffi_bg.wasm');
  final other = Uri.parse('./other/bip85_ffi_bg.wasm');
  final first = Bip85.init();
  final failed = first.then((_) => false, onError: (Object _) => true);
  if (!identical(first, Bip85.init(wasmUri: uri))) {
    throw StateError(
      'Default and explicit Wasm URIs did not share one attempt',
    );
  }
  await _checkConflict(other);
  if (!await failed) {
    throw StateError('Expected the initial Wasm fetch to fail');
  }
  checkNotInitialized();
  _checkLoads(wasm: 1);
  await _checkConflict(other); // The first attempt has already evaluated glue.
  await Bip85.init(wasmUri: uri);
  _checkLoads(wasm: 2);
  await _checkConflict(other);
  for (final entry in bip85Vectors.entries) {
    try {
      entry.value();
    } catch (_) {
      throw StateError('Web vector failed: ${entry.key}');
    }
  }
  web.document.body?.setAttribute('data-bip85-smoke', 'passed');
}

Future<void> _checkConflict(Uri uri) async {
  try {
    await Bip85.init(wasmUri: uri);
  } on Bip85Exception catch (error) {
    if (error.error is Bip85ConflictingInitError) return;
    rethrow;
  }
  throw StateError('Expected Wasm URI conflict');
}

void _checkLoads({required int wasm}) {
  if (bip85SmokeWasmRequests() != wasm ||
      !bip85SmokeOtherGlobalUnchanged() ||
      web.document.querySelectorAll(r'script[src$="/bip85_ffi.js"]').length !=
          1) {
    throw StateError(
      'Unexpected Wasm fetch count, glue count or global binding',
    );
  }
}
