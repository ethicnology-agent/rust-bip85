import 'dart:js_interop';

import 'package:bip85_entropy/bip85_entropy.dart';
import 'package:web/web.dart' as web;

import 'support/bip85_vectors.dart';

@JS()
external int bip85SmokeGlueRequests();

@JS()
external int bip85SmokeWasmRequests();

@JS()
external bool bip85SmokeOtherGlobalUnchanged();

@JS()
external bool bip85SmokeHasBindgen();

@JS()
external void bip85SmokeSetUnownedGlobal(String kind);

@JS()
external int bip85SmokeUnownedCalls();

@JS()
external void bip85SmokeReplaceBindgen();

@JS()
external void bip85SmokeRestoreBindgen();

@JS()
external int bip85SmokeTamperCalls();

Future<void> main() async {
  checkNotInitialized();
  final pageUri = Uri.parse(web.window.location.href);
  if (pageUri.queryParameters['mode'] == 'tamper') {
    await _checkTamper();
  } else {
    await _checkNormal(pageUri);
  }
  web.document.body?.setAttribute('data-bip85-smoke', 'passed');
}

Future<void> _checkNormal(Uri pageUri) async {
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
  final assetBase = pageUri.resolve('./');
  final sameOriginBase = web.HTMLBaseElement()..href = assetBase.toString();
  head.append(sameOriginBase);
  await _expectInitError(
    () => Bip85.init(wasmUri: Uri.parse('./missing_bg.wasm')),
    const Bip85InitFailedError(),
  );
  checkNotInitialized();
  _checkLoads(glue: 0, wasm: 0);
  await _checkUnownedGlobal('function');
  await _checkUnownedGlobal('null');
  await _expectInitError(
    () => Bip85.init(wasmUri: Uri.parse('./redirect_glue_bg.wasm')),
    const Bip85InitFailedError(),
  );
  if (bip85SmokeHasBindgen()) {
    throw StateError('Redirected glue installed a BIP85 initializer');
  }
  _checkLoads(glue: 0, wasm: 0);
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
  if (!bip85SmokeHasBindgen()) {
    throw StateError('Wasm redirect discarded the verified initializer');
  }
  // The first attempt already evaluated glue, even though the bridge failed.
  await _checkConflict(other, allowCrossOriginWasm: true);
  await _checkConflict(sameOriginUri);
  await _expectInitError(
    () => Bip85.init(wasmUri: uri, allowCrossOriginWasm: true),
    const Bip85InitFailedError(),
  );
  checkNotInitialized();
  _checkLoads(wasm: 2);
  await Bip85.init(wasmUri: uri, allowCrossOriginWasm: true);
  _checkLoads(wasm: 3);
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
}

Future<void> _checkUnownedGlobal(String kind) async {
  bip85SmokeSetUnownedGlobal(kind);
  try {
    await _expectInitError(Bip85.init, const Bip85InitFailedError());
    if (bip85SmokeUnownedCalls() != 0) {
      throw StateError('Initialization called the unowned global ($kind)');
    }
    _checkLoads(glue: 0, wasm: 0);
    checkNotInitialized();
  } finally {
    bip85SmokeSetUnownedGlobal('absent');
  }
}

Future<void> _checkTamper() async {
  await _expectInitError(Bip85.init, const Bip85InitFailedError());
  _checkLoads(wasm: 1);
  bip85SmokeReplaceBindgen();
  try {
    await _expectInitError(Bip85.init, const Bip85InitFailedError());
    if (bip85SmokeTamperCalls() != 0) {
      throw StateError('Initialization called the replaced initializer');
    }
    _checkLoads(wasm: 1);
  } finally {
    bip85SmokeRestoreBindgen();
  }
  await _expectInitError(Bip85.init, const Bip85InitFailedError());
  _checkLoads(wasm: 1);
  checkNotInitialized();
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

void _checkLoads({int glue = 1, required int wasm}) {
  final actualGlue = bip85SmokeGlueRequests();
  final actualWasm = bip85SmokeWasmRequests();
  if (actualGlue != glue ||
      actualWasm != wasm ||
      !bip85SmokeOtherGlobalUnchanged() ||
      web.document.querySelectorAll('script[src^="blob:"]').length != 0) {
    throw StateError(
      'Expected glue/Wasm requests $glue/$wasm, got $actualGlue/$actualWasm, '
      'or a Blob script or unrelated binding was left behind',
    );
  }
}
