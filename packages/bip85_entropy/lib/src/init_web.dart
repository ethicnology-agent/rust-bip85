import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated_web.dart'
    show ExternalLibrary;
import 'package:web/web.dart' as web;

import 'frb_generated/frb_generated.dart';
import 'models/errors.dart';

const _wasmBindgenName = 'bip85_entropy_wasm_bindgen';
const _wasmSuffix = '_bg.wasm';
final _defaultWasmUri = Uri.parse('./bip85_ffi_bg.wasm');
JSFunction? _loadedBindgen;
Uri? _loadedGlueUri;
bool _loadedGlueAllowCrossOrigin = false;
bool _gluePoisoned = false;

@JS('Object.is')
external bool _jsSameValue(JSAny? left, JSAny? right);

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
    final pageOrigin = web.window.location.origin;
    final filename = uri.pathSegments.last;
    final stem = filename.substring(0, filename.length - _wasmSuffix.length);
    final glueUri = uri.resolveUri(Uri(pathSegments: ['$stem.js']));
    if (_gluePoisoned) {
      throw const Bip85Exception(Bip85InitFailedError());
    }
    if (_loadedGlueUri == null) {
      if (_hasBindgenGlobal()) {
        throw const Bip85Exception(Bip85InitFailedError());
      }
      final response = await _fetchVerified(
        glueUri,
        pageOrigin: pageOrigin,
        allowCrossOriginWasm: allowCrossOriginWasm,
      );
      final glueSource = await response.text().toDart;
      if (_hasBindgenGlobal()) {
        throw const Bip85Exception(Bip85InitFailedError());
      }
      final blob = web.Blob(
        [glueSource].toJS,
        web.BlobPropertyBag(type: 'text/javascript'),
      );
      final blobUrl = web.URL.createObjectURL(blob);
      try {
        await _evaluateBlobScript(blobUrl);
      } finally {
        web.URL.revokeObjectURL(blobUrl);
      }
      // A script that evaluated may have created a lexical binding even if
      // its initializer is absent. Do not evaluate another copy in that case.
      _gluePoisoned = true;
      if (!_hasBindgenGlobal()) {
        throw const Bip85Exception(Bip85InitFailedError());
      }
      final candidate = _glueCandidate();
      if (candidate == null || !candidate.isA<JSFunction>()) {
        throw const Bip85Exception(Bip85InitFailedError());
      }
      _loadedBindgen = candidate as JSFunction;
      _loadedGlueUri = glueUri;
      _loadedGlueAllowCrossOrigin = allowCrossOriginWasm;
      _gluePoisoned = false;
    } else if (_loadedGlueUri != glueUri ||
        _loadedGlueAllowCrossOrigin != allowCrossOriginWasm) {
      throw const Bip85Exception(Bip85ConflictingInitError());
    }

    _verifiedBindgen();
    final response = await _fetchVerified(
      uri,
      pageOrigin: pageOrigin,
      allowCrossOriginWasm: allowCrossOriginWasm,
    );
    final wasmBytes = await response.arrayBuffer().toDart;
    final bindgen = _verifiedBindgen();
    // Pass the verified bytes so bindgen does not fetch the Wasm again.
    final options = JSObject()..setProperty('module_or_path'.toJS, wasmBytes);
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
    _verifiedBindgen();
  } on Bip85Exception {
    rethrow;
  } catch (_) {
    throw const Bip85Exception(Bip85InitFailedError());
  }
}

bool _hasBindgenGlobal() => web.window.has(_wasmBindgenName);

JSAny? _glueCandidate() =>
    web.window.getProperty<JSAny?>(_wasmBindgenName.toJS);

JSFunction _verifiedBindgen() {
  final loaded = _loadedBindgen;
  final poisoned = _gluePoisoned;
  _gluePoisoned = true;
  if (!poisoned && loaded != null && _hasBindgenGlobal()) {
    final candidate = _glueCandidate();
    if (candidate != null &&
        candidate.isA<JSFunction>() &&
        _jsSameValue(candidate, loaded)) {
      _gluePoisoned = false;
      return loaded;
    }
  }
  throw const Bip85Exception(Bip85InitFailedError());
}

Future<web.Response> _fetchVerified(
  Uri resourceUri, {
  required String pageOrigin,
  required bool allowCrossOriginWasm,
}) async {
  try {
    final response = await web.window
        .fetch(
          resourceUri.toString().toJS,
          web.RequestInit(
            credentials: allowCrossOriginWasm ? 'omit' : 'same-origin',
            mode: allowCrossOriginWasm ? 'cors' : 'same-origin',
            redirect: 'error',
          ),
        )
        .toDart;
    if (response.ok && !response.redirected && response.url.isNotEmpty) {
      final responseUri = Uri.parse(response.url);
      final expectedOrigin = allowCrossOriginWasm
          ? resourceUri.origin
          : pageOrigin;
      if ((responseUri.scheme == 'http' || responseUri.scheme == 'https') &&
          responseUri.origin == expectedOrigin) {
        return response;
      }
    }
  } catch (_) {
    throw const Bip85Exception(Bip85InitFailedError());
  }
  throw const Bip85Exception(Bip85InitFailedError());
}

Future<void> _evaluateBlobScript(String blobUrl) async {
  final script = web.HTMLScriptElement()..src = blobUrl;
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
  } finally {
    script.remove();
    await load.cancel();
    await error.cancel();
  }
}
