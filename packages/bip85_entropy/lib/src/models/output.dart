import 'dart:typed_data';

import 'errors.dart';
import 'types.dart';

sealed class Bip85Output {
  const Bip85Output();
}

final class Bip85MnemonicOutput extends Bip85Output {
  final Bip85Mnemonic mnemonic;

  const Bip85MnemonicOutput(this.mnemonic);

  @override
  bool operator ==(Object other) =>
      other is Bip85MnemonicOutput && mnemonic == other.mnemonic;

  @override
  int get hashCode => Object.hash(Bip85MnemonicOutput, mnemonic);

  @override
  String toString() => 'Bip85MnemonicOutput([redacted])';
}

final class Bip85WifOutput extends Bip85Output {
  final String wif;

  const Bip85WifOutput(this.wif);

  @override
  bool operator ==(Object other) => other is Bip85WifOutput && wif == other.wif;

  @override
  int get hashCode => Object.hash(Bip85WifOutput, wif);

  @override
  String toString() => 'Bip85WifOutput([redacted])';
}

final class Bip85XprvOutput extends Bip85Output {
  final String xprv;

  const Bip85XprvOutput(this.xprv);

  @override
  bool operator ==(Object other) =>
      other is Bip85XprvOutput && xprv == other.xprv;

  @override
  int get hashCode => Object.hash(Bip85XprvOutput, xprv);

  @override
  String toString() => 'Bip85XprvOutput([redacted])';
}

final class Bip85HexOutput extends Bip85Output {
  final String hex;

  const Bip85HexOutput(this.hex);

  @override
  bool operator ==(Object other) => other is Bip85HexOutput && hex == other.hex;

  @override
  int get hashCode => Object.hash(Bip85HexOutput, hex);

  @override
  String toString() => 'Bip85HexOutput([redacted])';
}

final class Bip85PasswordBase64Output extends Bip85Output {
  final String password;

  const Bip85PasswordBase64Output(this.password);

  @override
  bool operator ==(Object other) =>
      other is Bip85PasswordBase64Output && password == other.password;

  @override
  int get hashCode => Object.hash(Bip85PasswordBase64Output, password);

  @override
  String toString() => 'Bip85PasswordBase64Output([redacted])';
}

final class Bip85PasswordBase85Output extends Bip85Output {
  final String password;

  const Bip85PasswordBase85Output(this.password);

  @override
  bool operator ==(Object other) =>
      other is Bip85PasswordBase85Output && password == other.password;

  @override
  int get hashCode => Object.hash(Bip85PasswordBase85Output, password);

  @override
  String toString() => 'Bip85PasswordBase85Output([redacted])';
}

final class Bip85NostrOutput extends Bip85Output {
  final String nsec;

  const Bip85NostrOutput(this.nsec);

  @override
  bool operator ==(Object other) =>
      other is Bip85NostrOutput && nsec == other.nsec;

  @override
  int get hashCode => Object.hash(Bip85NostrOutput, nsec);

  @override
  String toString() => 'Bip85NostrOutput([redacted])';
}

final class Bip85DiceOutput extends Bip85Output {
  /// Caller-owned mutable buffer. Mutating or wiping it changes `==` and
  /// `hashCode`. Do not mutate it while this output is in a [Set] or used
  /// as a [Map] key.
  final Uint32List rolls;

  const Bip85DiceOutput(this.rolls);

  @override
  bool operator ==(Object other) =>
      other is Bip85DiceOutput && _listsEqual(rolls, other.rolls);

  @override
  int get hashCode => Object.hash(Bip85DiceOutput, Object.hashAll(rolls));

  @override
  String toString() => 'Bip85DiceOutput([redacted])';
}

final class Bip85CustomEntropyOutput extends Bip85Output {
  /// Caller-owned mutable buffer. Mutating or wiping it changes `==` and
  /// `hashCode`. Do not mutate it while this output is in a [Set] or used
  /// as a [Map] key.
  final Uint8List entropy;

  Bip85CustomEntropyOutput(this.entropy) {
    if (entropy.length != 64) {
      throw const Bip85Exception(Bip85InvalidLengthError());
    }
  }

  @override
  bool operator ==(Object other) =>
      other is Bip85CustomEntropyOutput && _listsEqual(entropy, other.entropy);

  @override
  int get hashCode =>
      Object.hash(Bip85CustomEntropyOutput, Object.hashAll(entropy));

  @override
  String toString() =>
      'Bip85CustomEntropyOutput([redacted ${entropy.length} bytes])';
}

bool _listsEqual(List<int> left, List<int> right) {
  if (left.length != right.length) return false;
  for (var i = 0; i < left.length; i++) {
    if (left[i] != right[i]) return false;
  }
  return true;
}
