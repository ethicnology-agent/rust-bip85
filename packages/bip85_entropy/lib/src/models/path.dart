import 'errors.dart';
import 'types.dart';

const _purpose = 83696968;
const _maxApplicationIndices = 253;

enum _Application {
  wif(2),
  xprv(32),
  bip39(39),
  dice(89101),
  nostr(128002),
  hex(128169),
  passwordBase64(707764),
  passwordBase85(707785),
  rsa(828365);

  final int number;

  const _Application(this.number);

  static _Application? fromNumber(int number) {
    for (final application in values) {
      if (application.number == number) return application;
    }
    return null;
  }
}

sealed class Bip85Path {
  final int applicationNumber;
  final List<int> indices;

  Bip85Path._(this.applicationNumber, List<int> indices)
    : indices = List.unmodifiable(indices);

  factory Bip85Path.bip39({
    required Bip85Language language,
    required Bip85WordCount wordCount,
    required int index,
  }) => fromComponents(_Application.bip39.number, [
    language.bip85Code,
    wordCount.words,
    index,
  ]);

  factory Bip85Path.wif({required int index}) =>
      fromComponents(_Application.wif.number, [index]);

  factory Bip85Path.xprv({required int index}) =>
      fromComponents(_Application.xprv.number, [index]);

  factory Bip85Path.hex({required int numBytes, required int index}) =>
      fromComponents(_Application.hex.number, [numBytes, index]);

  factory Bip85Path.passwordBase64({required int length, required int index}) =>
      fromComponents(_Application.passwordBase64.number, [length, index]);

  factory Bip85Path.passwordBase85({required int length, required int index}) =>
      fromComponents(_Application.passwordBase85.number, [length, index]);

  factory Bip85Path.nostr({required int identity, required int index}) =>
      fromComponents(_Application.nostr.number, [identity, index]);

  factory Bip85Path.dice({
    required int sides,
    required int rolls,
    required int index,
  }) => fromComponents(_Application.dice.number, [sides, rolls, index]);

  factory Bip85Path.rsa({
    required int keyBits,
    required int index,
    Bip85GpgSubKey? gpgSubKey,
  }) => fromComponents(_Application.rsa.number, [
    keyBits,
    index,
    if (gpgSubKey != null) gpgSubKey.code,
  ]);

  factory Bip85Path.custom(int applicationNumber, List<int> indices) =>
      _classify(applicationNumber, indices, customOnly: true);

  /// Parses a rooted path or an application-relative path with explicit app.
  static Bip85Path parse(String path) {
    final rooted = path.startsWith('m/');
    final segments = (rooted ? path.substring(2) : path).split('/').iterator;
    if (!segments.moveNext()) {
      throw const Bip85Exception(Bip85InvalidPathError());
    }
    final first = _parseComponent(segments.current);
    if (rooted != (first == _purpose)) {
      throw const Bip85Exception(Bip85InvalidPurposeError());
    }

    var applicationNumber = first;
    if (rooted) {
      if (!segments.moveNext()) {
        throw const Bip85Exception(Bip85InvalidArityError());
      }
      applicationNumber = _parseComponent(segments.current);
    }
    final indices = <int>[];
    while (segments.moveNext()) {
      if (indices.length == _maxApplicationIndices) {
        _checkArityEnvelope(
          _Application.fromNumber(applicationNumber),
          indices.length + 1,
        );
      }
      indices.add(_parseComponent(segments.current));
    }
    return fromComponents(applicationNumber, indices);
  }

  static Bip85Path fromComponents(int applicationNumber, List<int> indices) =>
      _classify(applicationNumber, indices);

  static Bip85Path _classify(
    int applicationNumber,
    List<int> indices, {
    bool customOnly = false,
  }) {
    checkHardenedU32(applicationNumber);
    final application = _Application.fromNumber(applicationNumber);
    if (customOnly && application != null) {
      throw const Bip85Exception(Bip85ReservedApplicationNumberError());
    }
    _checkArityEnvelope(application, indices.length);
    for (final index in indices) {
      checkHardenedU32(index);
    }
    return switch ((application, indices)) {
      (_Application.bip39, [final language, final words, final index]) =>
        Bip85Bip39Path._(
          Bip85Language.fromBip85Code(language),
          Bip85WordCount.fromWords(words),
          index,
        ),
      (_Application.wif, [final index]) => Bip85WifPath._(index),
      (_Application.xprv, [final index]) => Bip85XprvPath._(index),
      (_Application.hex, [final numBytes, final index]) => Bip85HexPath._(
        _checkLength(numBytes, 16, 64),
        index,
      ),
      (_Application.passwordBase64, [final length, final index]) =>
        Bip85PasswordBase64Path._(_checkLength(length, 20, 86), index),
      (_Application.passwordBase85, [final length, final index]) =>
        Bip85PasswordBase85Path._(_checkLength(length, 10, 80), index),
      (_Application.nostr, [final identity, final index]) => _classifyNostr(
        identity,
        index,
      ),
      (_Application.dice, [final sides, final rolls, final index]) =>
        _classifyDice(sides, rolls, index),
      (_Application.rsa, [final keyBits, final index]) => Bip85RsaPath._(
        keyBits,
        index,
        null,
      ),
      (_Application.rsa, [final keyBits, final index, final subKey]) =>
        Bip85RsaPath._(keyBits, index, Bip85GpgSubKey.fromCode(subKey)),
      (null, _) => Bip85CustomPath._(applicationNumber, indices),
      _ => throw const Bip85Exception(Bip85InvalidArityError()),
    };
  }

  String toCanonicalString() {
    final path = StringBuffer("m/$_purpose'/$applicationNumber'");
    for (final index in indices) {
      path.write("/$index'");
    }
    return path.toString();
  }

  @override
  String toString() => toCanonicalString();

  @override
  bool operator ==(Object other) {
    if (other is! Bip85Path ||
        applicationNumber != other.applicationNumber ||
        indices.length != other.indices.length) {
      return false;
    }
    for (var i = 0; i < indices.length; i++) {
      if (indices[i] != other.indices[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(applicationNumber, Object.hashAll(indices));
}

final class Bip85Bip39Path extends Bip85Path {
  final Bip85Language language;
  final Bip85WordCount wordCount;
  final int index;

  Bip85Bip39Path._(this.language, this.wordCount, this.index)
    : super._(_Application.bip39.number, [
        language.bip85Code,
        wordCount.words,
        index,
      ]);
}

final class Bip85WifPath extends Bip85Path {
  final int index;

  Bip85WifPath._(this.index) : super._(_Application.wif.number, [index]);
}

final class Bip85XprvPath extends Bip85Path {
  final int index;

  Bip85XprvPath._(this.index) : super._(_Application.xprv.number, [index]);
}

final class Bip85HexPath extends Bip85Path {
  final int numBytes;
  final int index;

  Bip85HexPath._(this.numBytes, this.index)
    : super._(_Application.hex.number, [numBytes, index]);
}

final class Bip85PasswordBase64Path extends Bip85Path {
  final int length;
  final int index;

  Bip85PasswordBase64Path._(this.length, this.index)
    : super._(_Application.passwordBase64.number, [length, index]);
}

final class Bip85PasswordBase85Path extends Bip85Path {
  final int length;
  final int index;

  Bip85PasswordBase85Path._(this.length, this.index)
    : super._(_Application.passwordBase85.number, [length, index]);
}

final class Bip85NostrPath extends Bip85Path {
  final int identity;
  final int index;

  Bip85NostrPath._(this.identity, this.index)
    : super._(_Application.nostr.number, [identity, index]);
}

final class Bip85DicePath extends Bip85Path {
  final int sides;
  final int rolls;
  final int index;

  Bip85DicePath._(this.sides, this.rolls, this.index)
    : super._(_Application.dice.number, [sides, rolls, index]);
}

final class Bip85RsaPath extends Bip85Path {
  final int keyBits;
  final int index;
  final Bip85GpgSubKey? gpgSubKey;

  Bip85RsaPath._(this.keyBits, this.index, this.gpgSubKey)
    : super._(_Application.rsa.number, [
        keyBits,
        index,
        if (gpgSubKey case final subKey?) subKey.code,
      ]);
}

final class Bip85CustomPath extends Bip85Path {
  Bip85CustomPath._(super.applicationNumber, super.indices) : super._();
}

void _checkArityEnvelope(_Application? application, int count) {
  if (count == 0 || (application != null && count > 3)) {
    throw const Bip85Exception(Bip85InvalidArityError());
  }
  if (count > _maxApplicationIndices) {
    throw const Bip85Exception(Bip85DepthOverflowError());
  }
}

int _parseComponent(String component) {
  if (component.isEmpty) throw const Bip85Exception(Bip85InvalidPathError());
  final hardened = switch (component.codeUnitAt(component.length - 1)) {
    0x27 || 0x48 || 0x68 => true, // ASCII ', H, h.
    _ => false,
  };
  final digitCount = hardened ? component.length - 1 : component.length;
  if (digitCount == 0 || (digitCount > 1 && component.codeUnitAt(0) == 0x30)) {
    throw const Bip85Exception(Bip85InvalidPathError());
  }
  for (var i = 0; i < digitCount; i++) {
    final digit = component.codeUnitAt(i);
    if (digit < 0x30 || digit > 0x39) {
      throw const Bip85Exception(Bip85InvalidPathError());
    }
  }
  if (!hardened) throw const Bip85Exception(Bip85NonHardenedIndexError());

  // Check before parsing so neither VM int overflow nor JavaScript rounding
  // can turn an oversized decimal component into a valid hardened index.
  const maximum = '2147483647';
  if (digitCount > maximum.length) {
    throw const Bip85Exception(Bip85IndexOutOfRangeError());
  }
  final digits = component.substring(0, digitCount);
  if (digitCount == maximum.length && digits.compareTo(maximum) > 0) {
    throw const Bip85Exception(Bip85IndexOutOfRangeError());
  }
  return int.parse(digits);
}

int _checkLength(int length, int min, int max) {
  if (length < min || length > max) {
    throw const Bip85Exception(Bip85InvalidLengthError());
  }
  return length;
}

Bip85NostrPath _classifyNostr(int identity, int index) {
  checkPositiveHardenedU32(identity);
  checkPositiveHardenedU32(index);
  return Bip85NostrPath._(identity, index);
}

Bip85DicePath _classifyDice(int sides, int rolls, int index) {
  if (sides < 2) throw const Bip85Exception(Bip85InvalidSidesError());
  if (rolls == 0) throw const Bip85Exception(Bip85InvalidRollCountError());
  return Bip85DicePath._(sides, rolls, index);
}
