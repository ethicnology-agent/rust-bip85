import 'dart:async';
import 'dart:js_interop_unsafe';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated_web.dart';
import 'package:web/web.dart' as web;

import 'frb_generated/frb_generated.dart';
import 'models/errors.dart';

const _wasmBindgenName = 'bip85_entropy_wasm_bindgen';
final _defaultWasmUri = Uri.parse('./bip85_ffi_bg.wasm');
Uri? _loadedGlueUri;

Uri normalizeWasmUri(Uri? wasmUri) =>
    Uri.parse(web.document.baseURI).resolveUri(wasmUri ?? _defaultWasmUri);

Future<void> initBridge(Uri? wasmUri) async {
  final uri = normalizeWasmUri(wasmUri);
  final segments = uri.pathSegments;
  const suffix = '_bg.wasm';
  if (segments.isEmpty ||
      !segments.last.endsWith(suffix) ||
      uri.hasQuery ||
      uri.hasFragment) {
    throw ArgumentError('Expected the URI of a wasm-bindgen _bg.wasm artifact');
  }
  final filename = segments.last;
  final stem = filename.substring(0, filename.length - suffix.length);
  final glueUri = uri.resolveUri(Uri(pathSegments: ['$stem.js']));
  if (_loadedGlueUri == null) {
    await _loadGlue(glueUri);
    // A loaded script may have declared a global lexical binding even when
    // it failed to export the expected function. Never evaluate it twice.
    _loadedGlueUri = glueUri;
  } else if (_loadedGlueUri != glueUri) {
    throw const Bip85Exception(Bip85ConflictingInitError());
  }

  final candidate = web.window.getProperty<JSAny?>(_wasmBindgenName.toJS);
  if (candidate == null || !candidate.isA<JSFunction>()) {
    throw StateError('BIP85 Wasm glue did not expose its initializer');
  }
  final bindgen = candidate as JSFunction;
  // FRB's default loader emits `bindgen.call(url)`, passing the URL as `this`.
  final options = JSObject()
    ..setProperty('module_or_path'.toJS, uri.toString().toJS);
  final promise = bindgen.callAsFunction(null, options) as JSPromise<JSAny?>;
  await promise.toDart;
  // Static analysis selects the native variant of the generated conditional
  // import; both web compilers select the web ExternalLibrary.
  await RustLib.init(
    // ignore: argument_type_not_assignable
    externalLibrary: const ExternalLibrary(
      debugInfo: 'BIP85 Wasm',
      wasmBindgenName: _wasmBindgenName,
    ),
  );
}

Future<void> _loadGlue(Uri glueUri) async {
  final script = web.HTMLScriptElement()..src = glueUri.toString();
  final ready = Completer<void>();
  final load = script.onLoad.listen((_) {
    if (!ready.isCompleted) ready.complete();
  });
  final error = script.onError.listen((_) {
    if (!ready.isCompleted) {
      script.remove();
      ready.completeError(StateError('Cannot load the BIP85 Wasm glue'));
    }
  });
  try {
    final head = web.document.head;
    if (head == null) throw StateError('Cannot find the document head');
    head.append(script);
    await ready.future;
  } finally {
    await load.cancel();
    await error.cancel();
  }
}
