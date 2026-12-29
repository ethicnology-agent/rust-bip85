/// A BIP-85 failure identified only by an allowlisted wire code.
sealed class Bip85Error {
  final String code;

  const Bip85Error._(this.code);

  static Bip85Error fromWireCode(String code) => switch (code) {
    'NotInitialized' => const Bip85NotInitializedError(),
    'ConflictingInit' => const Bip85ConflictingInitError(),
    'InvalidWasmUri' => const Bip85InvalidWasmUriError(),
    'InitFailed' => const Bip85InitFailedError(),
    'BridgePanic' => const Bip85BridgePanicError(),
    'InvalidRootKey' => const Bip85InvalidRootKeyError(),
    'UnsupportedKeyVersion' => const Bip85UnsupportedKeyVersionError(),
    'InvalidMasterKeyMetadata' => const Bip85InvalidMasterKeyMetadataError(),
    'DepthOverflow' => const Bip85DepthOverflowError(),
    'Bip32DerivationFailed' => const Bip85DerivationFailedError(),
    'InvalidPath' => const Bip85InvalidPathError(),
    'InvalidPurpose' => const Bip85InvalidPurposeError(),
    'NonHardenedIndex' => const Bip85NonHardenedIndexError(),
    'IndexOutOfRange' => const Bip85IndexOutOfRangeError(),
    'InvalidArity' => const Bip85InvalidArityError(),
    'InvalidLanguage' => const Bip85InvalidLanguageError(),
    'InvalidWordCount' => const Bip85InvalidWordCountError(),
    'InvalidLength' => const Bip85InvalidLengthError(),
    'InvalidSides' => const Bip85InvalidSidesError(),
    'InvalidRollCount' => const Bip85InvalidRollCountError(),
    'RollCountExceedsSyncLimit' => const Bip85RollCountExceedsSyncLimitError(),
    'InvalidGpgSubKey' => const Bip85InvalidGpgSubKeyError(),
    'ReservedIndex' => const Bip85ReservedIndexError(),
    'ReservedApplicationNumber' => const Bip85ReservedApplicationNumberError(),
    'DrngOnlyApplication' => const Bip85DrngOnlyApplicationError(),
    'ApplicationMismatch' => const Bip85ApplicationMismatchError(),
    'InvalidScalar' => const Bip85InvalidScalarError(),
    'EncodingFailed' => const Bip85EncodingFailedError(),
    'ConcurrentAccess' => const Bip85ConcurrentAccessError(),
    'HandlePoisoned' => const Bip85HandlePoisonedError(),
    'DisposedHandle' => const Bip85DisposedHandleError(),
    'ReadLimitExceeded' => const Bip85ReadLimitExceededError(),
    _ => const Bip85UnknownError(),
  };

  @override
  String toString() => 'Bip85Error($code)';
}

final class Bip85NotInitializedError extends Bip85Error {
  const Bip85NotInitializedError() : super._('NotInitialized');
}

final class Bip85ConflictingInitError extends Bip85Error {
  const Bip85ConflictingInitError() : super._('ConflictingInit');
}

final class Bip85InvalidWasmUriError extends Bip85Error {
  const Bip85InvalidWasmUriError() : super._('InvalidWasmUri');
}

final class Bip85InitFailedError extends Bip85Error {
  const Bip85InitFailedError() : super._('InitFailed');
}

final class Bip85BridgePanicError extends Bip85Error {
  const Bip85BridgePanicError() : super._('BridgePanic');
}

final class Bip85InvalidRootKeyError extends Bip85Error {
  const Bip85InvalidRootKeyError() : super._('InvalidRootKey');
}

final class Bip85UnsupportedKeyVersionError extends Bip85Error {
  const Bip85UnsupportedKeyVersionError() : super._('UnsupportedKeyVersion');
}

final class Bip85InvalidMasterKeyMetadataError extends Bip85Error {
  const Bip85InvalidMasterKeyMetadataError()
    : super._('InvalidMasterKeyMetadata');
}

final class Bip85DepthOverflowError extends Bip85Error {
  const Bip85DepthOverflowError() : super._('DepthOverflow');
}

final class Bip85DerivationFailedError extends Bip85Error {
  const Bip85DerivationFailedError() : super._('Bip32DerivationFailed');
}

final class Bip85InvalidPathError extends Bip85Error {
  const Bip85InvalidPathError() : super._('InvalidPath');
}

final class Bip85InvalidPurposeError extends Bip85Error {
  const Bip85InvalidPurposeError() : super._('InvalidPurpose');
}

final class Bip85NonHardenedIndexError extends Bip85Error {
  const Bip85NonHardenedIndexError() : super._('NonHardenedIndex');
}

final class Bip85IndexOutOfRangeError extends Bip85Error {
  const Bip85IndexOutOfRangeError() : super._('IndexOutOfRange');
}

final class Bip85InvalidArityError extends Bip85Error {
  const Bip85InvalidArityError() : super._('InvalidArity');
}

final class Bip85InvalidLanguageError extends Bip85Error {
  const Bip85InvalidLanguageError() : super._('InvalidLanguage');
}

final class Bip85InvalidWordCountError extends Bip85Error {
  const Bip85InvalidWordCountError() : super._('InvalidWordCount');
}

final class Bip85InvalidLengthError extends Bip85Error {
  const Bip85InvalidLengthError() : super._('InvalidLength');
}

final class Bip85InvalidSidesError extends Bip85Error {
  const Bip85InvalidSidesError() : super._('InvalidSides');
}

final class Bip85InvalidRollCountError extends Bip85Error {
  const Bip85InvalidRollCountError() : super._('InvalidRollCount');
}

final class Bip85RollCountExceedsSyncLimitError extends Bip85Error {
  const Bip85RollCountExceedsSyncLimitError()
    : super._('RollCountExceedsSyncLimit');
}

final class Bip85InvalidGpgSubKeyError extends Bip85Error {
  const Bip85InvalidGpgSubKeyError() : super._('InvalidGpgSubKey');
}

final class Bip85ReservedIndexError extends Bip85Error {
  const Bip85ReservedIndexError() : super._('ReservedIndex');
}

final class Bip85ReservedApplicationNumberError extends Bip85Error {
  const Bip85ReservedApplicationNumberError()
    : super._('ReservedApplicationNumber');
}

final class Bip85DrngOnlyApplicationError extends Bip85Error {
  const Bip85DrngOnlyApplicationError() : super._('DrngOnlyApplication');
}

final class Bip85ApplicationMismatchError extends Bip85Error {
  const Bip85ApplicationMismatchError() : super._('ApplicationMismatch');
}

final class Bip85InvalidScalarError extends Bip85Error {
  const Bip85InvalidScalarError() : super._('InvalidScalar');
}

final class Bip85EncodingFailedError extends Bip85Error {
  const Bip85EncodingFailedError() : super._('EncodingFailed');
}

final class Bip85ConcurrentAccessError extends Bip85Error {
  const Bip85ConcurrentAccessError() : super._('ConcurrentAccess');
}

final class Bip85HandlePoisonedError extends Bip85Error {
  const Bip85HandlePoisonedError() : super._('HandlePoisoned');
}

final class Bip85DisposedHandleError extends Bip85Error {
  const Bip85DisposedHandleError() : super._('DisposedHandle');
}

final class Bip85ReadLimitExceededError extends Bip85Error {
  const Bip85ReadLimitExceededError() : super._('ReadLimitExceeded');
}

final class Bip85UnknownError extends Bip85Error {
  const Bip85UnknownError() : super._('Unknown');
}

final class Bip85Exception implements Exception {
  final Bip85Error error;

  const Bip85Exception(this.error);

  String get code => error.code;

  @override
  String toString() => 'Bip85Exception($code)';

  @override
  bool operator ==(Object other) =>
      other is Bip85Exception && code == other.code;

  @override
  int get hashCode => code.hashCode;
}

const maxHardenedIndex = 0x7fffffff;
const maxSyncDrngReadBytes = 1048576;
const maxSyncDiceRolls = 65536;

void checkHardenedU32(int value) {
  if (value < 0 || value > maxHardenedIndex) {
    throw const Bip85Exception(Bip85IndexOutOfRangeError());
  }
}

void checkPositiveHardenedU32(int value) {
  checkHardenedU32(value);
  if (value == 0) throw const Bip85Exception(Bip85ReservedIndexError());
}

void checkDrngReadCount(int count) =>
    _checkReadCount(count, maxSyncDrngReadBytes);

void checkSyncDiceCount(int count) => _checkReadCount(count, maxSyncDiceRolls);

void _checkReadCount(int count, int maximum) {
  if (count < 0 || count > maximum) {
    throw const Bip85Exception(Bip85ReadLimitExceededError());
  }
}
