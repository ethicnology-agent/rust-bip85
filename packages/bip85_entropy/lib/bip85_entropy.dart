import 'dart:typed_data';

import 'package:flutter_rust_bridge/flutter_rust_bridge.dart'
    show PanicException;

import 'src/frb_generated/api.dart' as wire;
import 'src/init_io.dart' if (dart.library.js_interop) 'src/init_web.dart';
import 'src/models/errors.dart';
import 'src/models/errors.dart'
    as errors
    show maxSyncDiceRolls, maxSyncDrngReadBytes;
import 'src/models/output.dart';
import 'src/models/path.dart';
import 'src/models/types.dart';

export 'src/models/errors.dart'
    show
        Bip85Error,
        Bip85NotInitializedError,
        Bip85ConflictingInitError,
        Bip85InvalidWasmUriError,
        Bip85InitFailedError,
        Bip85BridgePanicError,
        Bip85InvalidRootKeyError,
        Bip85UnsupportedKeyVersionError,
        Bip85InvalidMasterKeyMetadataError,
        Bip85DepthOverflowError,
        Bip85DerivationFailedError,
        Bip85InvalidPathError,
        Bip85InvalidPurposeError,
        Bip85NonHardenedIndexError,
        Bip85IndexOutOfRangeError,
        Bip85InvalidArityError,
        Bip85InvalidLanguageError,
        Bip85InvalidWordCountError,
        Bip85InvalidLengthError,
        Bip85InvalidSidesError,
        Bip85InvalidRollCountError,
        Bip85RollCountExceedsSyncLimitError,
        Bip85InvalidGpgSubKeyError,
        Bip85ReservedIndexError,
        Bip85ReservedApplicationNumberError,
        Bip85DrngOnlyApplicationError,
        Bip85ApplicationMismatchError,
        Bip85InvalidScalarError,
        Bip85EncodingFailedError,
        Bip85ConcurrentAccessError,
        Bip85HandlePoisonedError,
        Bip85DisposedHandleError,
        Bip85ReadLimitExceededError,
        Bip85UnknownError,
        Bip85Exception;
export 'src/models/output.dart';
export 'src/models/path.dart';
export 'src/models/types.dart';

/// Synchronous BIP-85 derivation after initialization in the current isolate.
abstract final class Bip85 {
  static const purpose = 83696968;
  static const pathPrefix = "m/83696968'";
  static const gpgCreationTimestamp = 1231006505;
  static const maxSyncDiceRolls = errors.maxSyncDiceRolls;
  static const maxSyncDrngReadBytes = errors.maxSyncDrngReadBytes;

  static Future<void>? _initializing;
  static Object? _activePolicy;
  static bool _initialized = false;

  /// Calls with the same effective policy share one future in this isolate.
  ///
  /// On Web, cross-origin Wasm and its JavaScript glue require explicit opt-in.
  /// Once Web glue loads, retries must use the same policy. On native platforms
  /// the Wasm options are ignored. Initialization errors complete the future.
  static Future<void> init({Uri? wasmUri, bool allowCrossOriginWasm = false}) {
    final Object? policy;
    try {
      policy = normalizeInitPolicy(
        wasmUri,
        allowCrossOriginWasm: allowCrossOriginWasm,
      );
    } on Bip85Exception catch (error) {
      return Future<void>.error(error);
    } catch (_) {
      return Future<void>.error(
        const Bip85Exception(Bip85InvalidWasmUriError()),
      );
    }
    if (_initializing case final active?) {
      if (policy != _activePolicy) {
        return Future<void>.error(
          const Bip85Exception(Bip85ConflictingInitError()),
        );
      }
      return active;
    }
    _activePolicy = policy;
    return _initializing = _init(wasmUri, allowCrossOriginWasm);
  }

  static Future<void> _init(Uri? wasmUri, bool allowCrossOriginWasm) async {
    try {
      await initBridge(wasmUri, allowCrossOriginWasm: allowCrossOriginWasm);
      _initialized = true;
    } on Bip85Exception {
      _activePolicy = null;
      _initializing = null;
      rethrow;
    } catch (_) {
      _activePolicy = null;
      _initializing = null;
      throw const Bip85Exception(Bip85InitFailedError());
    }
  }

  static Uint8List deriveEntropy({
    required String xprv,
    required Bip85Path path,
  }) {
    _requireInit();
    _checkRootString(xprv);
    return _invoke(
      () => wire.deriveEntropy(
        root: xprv,
        app: path.applicationNumber,
        params: path.indices,
      ),
    );
  }

  static Bip85Drng openDrng({required String xprv, required Bip85Path path}) {
    _requireInit();
    _checkRootString(xprv);
    return Bip85Drng._(
      _invoke(
        () => wire.DrngHandle.open(
          root: xprv,
          app: path.applicationNumber,
          params: path.indices,
        ),
      ),
    );
  }

  static Bip85Output derive({required String xprv, required Bip85Path path}) {
    _requireInit();
    _checkRootString(xprv);
    return switch (path) {
      Bip85Bip39Path() => Bip85MnemonicOutput(
        deriveMnemonic(
          xprv: xprv,
          language: path.language,
          wordCount: path.wordCount,
          index: path.index,
        ),
      ),
      Bip85WifPath() => Bip85WifOutput(
        deriveWif(xprv: xprv, index: path.index),
      ),
      Bip85XprvPath() => Bip85XprvOutput(
        deriveXprv(xprv: xprv, index: path.index),
      ),
      Bip85HexPath() => Bip85HexOutput(
        deriveHex(xprv: xprv, numBytes: path.numBytes, index: path.index),
      ),
      Bip85PasswordBase64Path() => Bip85PasswordBase64Output(
        derivePasswordBase64(
          xprv: xprv,
          length: path.length,
          index: path.index,
        ),
      ),
      Bip85PasswordBase85Path() => Bip85PasswordBase85Output(
        derivePasswordBase85(
          xprv: xprv,
          length: path.length,
          index: path.index,
        ),
      ),
      Bip85NostrPath() => Bip85NostrOutput(
        deriveNostr(xprv: xprv, identity: path.identity, index: path.index),
      ),
      Bip85DicePath() => Bip85DiceOutput(
        deriveDice(
          xprv: xprv,
          sides: path.sides,
          rolls: path.rolls,
          index: path.index,
        ),
      ),
      Bip85RsaPath() => _validatePathAfterRoot(
        xprv,
        () => throw const Bip85Exception(Bip85DrngOnlyApplicationError()),
      ),
      Bip85CustomPath() => Bip85CustomEntropyOutput(
        deriveEntropy(xprv: xprv, path: path),
      ),
    };
  }

  static Bip85Output deriveFromPath({
    required String xprv,
    required String path,
  }) {
    _requireInit();
    final parsed = _validatePathAfterRoot(xprv, () => Bip85Path.parse(path));
    return derive(xprv: xprv, path: parsed);
  }

  static Bip85Mnemonic deriveMnemonic({
    required String xprv,
    required Bip85Language language,
    required Bip85WordCount wordCount,
    required int index,
  }) {
    _requireInit();
    _validatePathAfterRoot(xprv, () => checkHardenedU32(index));
    final result = _invoke(
      () => wire.deriveMnemonic(
        root: xprv,
        languageCode: language.bip85Code,
        wordCount: wordCount.words,
        index: index,
      ),
    );
    return Bip85Mnemonic(
      words: result.words,
      language: Bip85Language.fromBip85Code(result.languageCode),
      wordCount: Bip85WordCount.fromWords(result.wordCount),
    );
  }

  static String deriveWif({required String xprv, required int index}) {
    _requireInit();
    _validatePathAfterRoot(xprv, () => checkHardenedU32(index));
    return _invoke(() => wire.deriveWif(root: xprv, index: index));
  }

  static String deriveXprv({required String xprv, required int index}) {
    _requireInit();
    _validatePathAfterRoot(xprv, () => checkHardenedU32(index));
    return _invoke(() => wire.deriveXprv(root: xprv, index: index));
  }

  static String deriveHex({
    required String xprv,
    required int numBytes,
    required int index,
  }) {
    _requireInit();
    _validatePathAfterRoot(
      xprv,
      () => Bip85Path.hex(numBytes: numBytes, index: index),
    );
    return _invoke(
      () => wire.deriveHex(root: xprv, numBytes: numBytes, index: index),
    );
  }

  static String derivePasswordBase64({
    required String xprv,
    required int length,
    required int index,
  }) {
    _requireInit();
    _validatePathAfterRoot(
      xprv,
      () => Bip85Path.passwordBase64(length: length, index: index),
    );
    return _invoke(
      () => wire.derivePasswordBase64(root: xprv, length: length, index: index),
    );
  }

  static String derivePasswordBase85({
    required String xprv,
    required int length,
    required int index,
  }) {
    _requireInit();
    _validatePathAfterRoot(
      xprv,
      () => Bip85Path.passwordBase85(length: length, index: index),
    );
    return _invoke(
      () => wire.derivePasswordBase85(root: xprv, length: length, index: index),
    );
  }

  static String deriveNostr({
    required String xprv,
    required int identity,
    required int index,
  }) {
    _requireInit();
    _validatePathAfterRoot(
      xprv,
      () => Bip85Path.nostr(identity: identity, index: index),
    );
    return _invoke(
      () => wire.deriveNostr(root: xprv, identity: identity, index: index),
    );
  }

  static Uint8List deriveNostrBytes({
    required String xprv,
    required int identity,
    required int index,
  }) {
    _requireInit();
    _validatePathAfterRoot(
      xprv,
      () => Bip85Path.nostr(identity: identity, index: index),
    );
    return _invoke(
      () => wire.deriveNostrBytes(root: xprv, identity: identity, index: index),
    );
  }

  static String nsecEncode({required Uint8List keyBytes}) {
    _requireInit();
    if (keyBytes.length != 32)
      throw const Bip85Exception(Bip85InvalidLengthError());
    return _invoke(() => wire.nsecEncode(keyBytes: keyBytes));
  }

  static Uint32List deriveDice({
    required String xprv,
    required int sides,
    required int rolls,
    required int index,
  }) {
    _requireInit();
    _validatePathAfterRoot(xprv, () {
      Bip85Path.dice(sides: sides, rolls: rolls, index: index);
      if (rolls > maxSyncDiceRolls) {
        throw const Bip85Exception(Bip85RollCountExceedsSyncLimitError());
      }
    });
    return _invoke(
      () =>
          wire.deriveDice(root: xprv, sides: sides, rolls: rolls, index: index),
    );
  }

  static Bip85DiceReader openDice({
    required String xprv,
    required int sides,
    required int rolls,
    required int index,
  }) {
    _requireInit();
    _validatePathAfterRoot(
      xprv,
      () => Bip85Path.dice(sides: sides, rolls: rolls, index: index),
    );
    return Bip85DiceReader._(
      _invoke(
        () => wire.DiceHandle.open(
          root: xprv,
          sides: sides,
          rolls: rolls,
          index: index,
        ),
      ),
    );
  }

  static void _requireInit() {
    if (!_initialized) throw const Bip85Exception(Bip85NotInitializedError());
  }
}

final class Bip85Drng {
  final wire.DrngHandle _handle;

  Bip85Drng._(this._handle);

  bool get isDisposed => _invoke(_handle.isReaderDisposed);

  Uint8List read(int byteCount) {
    if (byteCount < 0 || byteCount > Bip85.maxSyncDrngReadBytes) {
      if (isDisposed) throw const Bip85Exception(Bip85DisposedHandleError());
      checkDrngReadCount(byteCount);
    }
    return _invoke(() => _handle.read(count: byteCount));
  }

  void dispose() => _invoke(_handle.closeReader);
}

final class Bip85DiceReader {
  final wire.DiceHandle _handle;

  Bip85DiceReader._(this._handle);

  bool get isDisposed => _invoke(_handle.isReaderDisposed);
  int get remainingRolls => _invoke(_handle.remainingRolls);
  bool get isExhausted => _invoke(_handle.isExhausted);

  Uint32List readRolls(int maxCount) {
    if (maxCount < 0 || maxCount > Bip85.maxSyncDiceRolls) {
      if (isDisposed) throw const Bip85Exception(Bip85DisposedHandleError());
      checkSyncDiceCount(maxCount);
    }
    return _invoke(() => _handle.readRolls(maxCount: maxCount));
  }

  void dispose() => _invoke(_handle.closeReader);
}

T _invoke<T>(T Function() call) {
  try {
    return call();
  } on String catch (code) {
    throw Bip85Exception(Bip85Error.fromWireCode(code));
  } on PanicException {
    throw const Bip85Exception(Bip85BridgePanicError());
  }
}

void _checkRootString(String xprv) {
  if (xprv.isEmpty || xprv.length > 112) {
    throw const Bip85Exception(Bip85InvalidRootKeyError());
  }
}

T _validatePathAfterRoot<T>(String xprv, T Function() buildPath) {
  _checkRootString(xprv);
  try {
    return buildPath();
  } on Bip85Exception {
    // Successful derivations already parse the root on the Rust side.
    _invoke(() => wire.validateRoot(root: xprv));
    rethrow;
  }
}
