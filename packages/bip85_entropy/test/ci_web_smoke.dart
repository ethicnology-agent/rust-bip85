import 'dart:js_interop';

import 'package:bip85_entropy/bip85_entropy.dart';
import 'package:web/web.dart' as web;

import 'support/bip85_vectors.dart';

@JS()
external int bip85SmokeWasmRequests();

@JS()
external bool bip85SmokeOtherGlobalUnchanged();

@JS()
external void bip85SmokeSetUnownedGlobal(bool installed);

@JS()
external int bip85SmokeUnownedCalls();

Future<void> main() async {
  checkNotInitialized();
  for (final input in [
    './invalid.wasm',
    './_bg.wasm',
    './bip85_ffi_bg.wasm?',
    './bip85_ffi_bg.wasm#',
    'ftp://example.invalid/bip85_ffi_bg.wasm',
    'https://bip85-cross-origin.invalid/bip85_ffi_bg.wasm',
  ]) {
    await _expectInitError(
      () => Bip85.init(wasmUri: Uri.parse(input)),
      const Bip85InvalidWasmUriError(),
    );
  }
  final head = web.document.head;
  if (head == null) throw StateError('Expected the document head');
  final pageUri = Uri.parse(web.window.location.href);
  final assetBase = pageUri.resolve('./');
  final sameOriginBase = web.HTMLBaseElement()..href = assetBase.toString();
  head.append(sameOriginBase);
  await _expectInitError(
    () => Bip85.init(wasmUri: Uri.parse('./missing_bg.wasm')),
    const Bip85InitFailedError(),
  );
  checkNotInitialized();
  if (web.document.querySelectorAll(r'script[src$="/missing.js"]').length !=
      0) {
    throw StateError('Failed glue script was not removed');
  }
  await _checkUnownedGlobal();
  sameOriginBase.remove();

  // The smoke server serves both names and allows cross-origin Wasm fetches.
  final alternateBase = assetBase.replace(
    host: assetBase.host == 'localhost' ? '127.0.0.1' : 'localhost',
  );
  final crossOriginBase = web.HTMLBaseElement()
    ..href = alternateBase.toString();
  head.append(crossOriginBase);
  await _expectInitError(Bip85.init, const Bip85InvalidWasmUriError());
  final uri = Uri.parse('./bip85_ffi_bg.wasm');
  final other = Uri.parse('./other/bip85_ffi_bg.wasm');
  final sameOriginUri = assetBase.resolveUri(uri);
  final first = Bip85.init(allowCrossOriginWasm: true);
  final failed = _expectInitError(() => first, const Bip85InitFailedError());
  if (!identical(first, Bip85.init(wasmUri: uri, allowCrossOriginWasm: true))) {
    throw StateError(
      'Default and explicit Wasm URIs did not share one attempt',
    );
  }
  await _checkConflict(other, allowCrossOriginWasm: true);
  await _checkConflict(sameOriginUri);
  await failed;
  checkNotInitialized();
  _checkLoads(wasm: 1);
  // The first attempt already evaluated glue, even though the bridge failed.
  await _checkConflict(other, allowCrossOriginWasm: true);
  await _checkConflict(sameOriginUri);
  await Bip85.init(wasmUri: uri, allowCrossOriginWasm: true);
  _checkLoads(wasm: 2);
  await _checkConflict(other, allowCrossOriginWasm: true);
  await _checkConflict(sameOriginUri);
  for (final entry in bip85Vectors.entries) {
    try {
      entry.value();
    } catch (_) {
      throw StateError('Web vector failed: ${entry.key}');
    }
  }
  crossOriginBase.remove();
  web.document.body?.setAttribute('data-bip85-smoke', 'passed');
}

Future<void> _checkUnownedGlobal() async {
  bip85SmokeSetUnownedGlobal(true);
  try {
    await _expectInitError(Bip85.init, const Bip85InitFailedError());
    if (bip85SmokeUnownedCalls() != 0 ||
        bip85SmokeWasmRequests() != 0 ||
        web.document.querySelectorAll(r'script[src$="/bip85_ffi.js"]').length !=
            0) {
      throw StateError('Initialization used or replaced the unowned global');
    }
    checkNotInitialized();
  } finally {
    bip85SmokeSetUnownedGlobal(false);
  }
}

Future<void> _checkConflict(Uri uri, {bool allowCrossOriginWasm = false}) =>
    _expectInitError(
      () =>
          Bip85.init(wasmUri: uri, allowCrossOriginWasm: allowCrossOriginWasm),
      const Bip85ConflictingInitError(),
    );

Future<void> _expectInitError(
  Future<void> Function() init,
  Bip85Error expected,
) async {
  // A synchronous throw must fail the test, even with the expected error code.
  final pending = init();
  try {
    await pending;
  } on Bip85Exception catch (error) {
    if (error.error.runtimeType == expected.runtimeType &&
        error.code == expected.code) {
      return;
    }
    rethrow;
  }
  throw StateError('Expected initialization to fail with ${expected.code}');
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
