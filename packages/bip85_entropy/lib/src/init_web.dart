import 'dart:async';
import 'dart:js_interop_unsafe';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated_web.dart';
import 'package:web/web.dart' as web;

import 'frb_generated/frb_generated.dart';
import 'models/errors.dart';

const _wasmBindgenName = 'bip85_entropy_wasm_bindgen';
const _wasmSuffix = '_bg.wasm';
final _defaultWasmUri = Uri.parse('./bip85_ffi_bg.wasm');
Uri? _loadedGlueUri;
bool _loadedGlueAllowCrossOrigin = false;
bool _gluePoisoned = false;

Object normalizeInitPolicy(
  Uri? wasmUri, {
  required bool allowCrossOriginWasm,
}) => (_resolveWasmUri(wasmUri, allowCrossOriginWasm), allowCrossOriginWasm);

Uri _resolveWasmUri(Uri? wasmUri, bool allowCrossOriginWasm) {
  final String baseURI;
  final String pageOrigin;
  try {
    baseURI = web.document.baseURI;
    pageOrigin = web.window.location.origin;
  } catch (_) {
    throw const Bip85Exception(Bip85InitFailedError());
  }

  final Uri uri;
  try {
    uri = Uri.parse(baseURI).resolveUri(wasmUri ?? _defaultWasmUri);
  } on FormatException {
    throw const Bip85Exception(Bip85InvalidWasmUriError());
  }
  final segments = uri.pathSegments;
  if ((uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      segments.isEmpty ||
      !segments.last.endsWith(_wasmSuffix) ||
      segments.last.length <= _wasmSuffix.length ||
      (!allowCrossOriginWasm && uri.origin != pageOrigin)) {
    throw const Bip85Exception(Bip85InvalidWasmUriError());
  }
  return uri;
}

Future<void> initBridge(
  Uri? wasmUri, {
  required bool allowCrossOriginWasm,
}) async {
  try {
    final uri = _resolveWasmUri(wasmUri, allowCrossOriginWasm);
    final filename = uri.pathSegments.last;
    final stem = filename.substring(0, filename.length - _wasmSuffix.length);
    final glueUri = uri.resolveUri(Uri(pathSegments: ['$stem.js']));
    if (_gluePoisoned) {
      throw const Bip85Exception(Bip85InitFailedError());
    }
    if (_loadedGlueUri == null) {
      if (_glueCandidate() != null) {
        throw const Bip85Exception(Bip85InitFailedError());
      }
      await _loadGlue(glueUri);
      // A script that evaluated may have created a lexical binding even if
      // its initializer is absent. Do not evaluate another copy in that case.
      _gluePoisoned = true;
      final candidate = _glueCandidate();
      if (candidate == null || !candidate.isA<JSFunction>()) {
        throw const Bip85Exception(Bip85InitFailedError());
      }
      _loadedGlueUri = glueUri;
      _loadedGlueAllowCrossOrigin = allowCrossOriginWasm;
      _gluePoisoned = false;
    } else if (_loadedGlueUri != glueUri ||
        _loadedGlueAllowCrossOrigin != allowCrossOriginWasm) {
      throw const Bip85Exception(Bip85ConflictingInitError());
    }

    final candidate = _glueCandidate();
    if (candidate == null || !candidate.isA<JSFunction>()) {
      throw const Bip85Exception(Bip85InitFailedError());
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
  } on Bip85Exception {
    rethrow;
  } catch (_) {
    throw const Bip85Exception(Bip85InitFailedError());
  }
}

JSAny? _glueCandidate() =>
    web.window.getProperty<JSAny?>(_wasmBindgenName.toJS);

Future<void> _loadGlue(Uri glueUri) async {
  final script = web.HTMLScriptElement()..src = glueUri.toString();
  final ready = Completer<void>();
  final load = script.onLoad.listen((_) {
    if (!ready.isCompleted) ready.complete();
  });
  final error = script.onError.listen((_) {
    if (!ready.isCompleted) {
      ready.completeError(const Bip85Exception(Bip85InitFailedError()));
    }
  });
  try {
    final head = web.document.head;
    if (head == null) throw const Bip85Exception(Bip85InitFailedError());
    head.append(script);
    await ready.future;
  } catch (_) {
    script.remove();
    rethrow;
  } finally {
    await load.cancel();
    await error.cancel();
  }
}
