import 'dart:collection';
import 'dart:typed_data';

import 'package:bip85_entropy/src/models/errors.dart';
import 'package:bip85_entropy/src/models/output.dart';
import 'package:bip85_entropy/src/models/path.dart';
import 'package:bip85_entropy/src/models/types.dart';
import 'package:test/test.dart';

Matcher _throws(Bip85Error error) => throwsA(Bip85Exception(error));

void main() {
  group('wire errors', () {
    const codes = <String, Bip85Error>{
      'ConflictingInit': Bip85ConflictingInitError(),
      'NotInitialized': Bip85NotInitializedError(),
      'InvalidWasmUri': Bip85InvalidWasmUriError(),
      'InitFailed': Bip85InitFailedError(),
      'BridgePanic': Bip85BridgePanicError(),
      'InvalidRootKey': Bip85InvalidRootKeyError(),
      'UnsupportedKeyVersion': Bip85UnsupportedKeyVersionError(),
      'InvalidMasterKeyMetadata': Bip85InvalidMasterKeyMetadataError(),
      'DepthOverflow': Bip85DepthOverflowError(),
      'Bip32DerivationFailed': Bip85DerivationFailedError(),
      'InvalidPath': Bip85InvalidPathError(),
      'InvalidPurpose': Bip85InvalidPurposeError(),
      'NonHardenedIndex': Bip85NonHardenedIndexError(),
      'IndexOutOfRange': Bip85IndexOutOfRangeError(),
      'InvalidArity': Bip85InvalidArityError(),
      'InvalidLanguage': Bip85InvalidLanguageError(),
      'InvalidWordCount': Bip85InvalidWordCountError(),
      'InvalidLength': Bip85InvalidLengthError(),
      'InvalidSides': Bip85InvalidSidesError(),
      'InvalidRollCount': Bip85InvalidRollCountError(),
      'RollCountExceedsSyncLimit': Bip85RollCountExceedsSyncLimitError(),
      'InvalidGpgSubKey': Bip85InvalidGpgSubKeyError(),
      'ReservedIndex': Bip85ReservedIndexError(),
      'ReservedApplicationNumber': Bip85ReservedApplicationNumberError(),
      'DrngOnlyApplication': Bip85DrngOnlyApplicationError(),
      'ApplicationMismatch': Bip85ApplicationMismatchError(),
      'InvalidScalar': Bip85InvalidScalarError(),
      'EncodingFailed': Bip85EncodingFailedError(),
      'ConcurrentAccess': Bip85ConcurrentAccessError(),
      'HandlePoisoned': Bip85HandlePoisonedError(),
      'DisposedHandle': Bip85DisposedHandleError(),
      'ReadLimitExceeded': Bip85ReadLimitExceededError(),
      'Unknown': Bip85UnknownError(),
    };
    for (final MapEntry(:key, :value) in codes.entries) {
      test(key, () {
        final error = Bip85Error.fromWireCode(key);
        expect(error.runtimeType, value.runtimeType);
        expect(error.code, key);
        final exception = Bip85Exception(error);
        expect(exception, Bip85Exception(value));
        expect(exception.hashCode, Bip85Exception(value).hashCode);
        expect(exception.toString(), 'Bip85Exception($key)');
      });
    }
    test('unknown errors discard all foreign text', () {
      for (final input in [
        '',
        'InvalidPath\nsynthetic-secret',
        'invalidpath',
      ]) {
        final error = Bip85Error.fromWireCode(input);
        expect(error, isA<Bip85UnknownError>());
        expect(error.toString(), 'Bip85Error(Unknown)');
        expect(Bip85Exception(error).toString(), 'Bip85Exception(Unknown)');
      }
      expect(
        const Bip85Exception(Bip85UnknownError()),
        isNot(const Bip85Exception(Bip85InvalidPathError())),
      );
    });
  });

  group('pre-FFI bounds', () {
    const outOfRange = [-1, 2147483648, 4294967296, 9007199254740992];
    test('maximum hardened value is allowed without a signed cast', () {
      expect(maxHardenedIndex, 2147483647);
      expect(maxSyncDrngReadBytes, 1048576);
      expect(maxSyncDiceRolls, 65536);
      checkHardenedU32(0);
      checkHardenedU32(maxHardenedIndex);
      checkPositiveHardenedU32(1);
      checkPositiveHardenedU32(maxHardenedIndex);
      for (final value in outOfRange) {
        expect(
          () => checkHardenedU32(value),
          _throws(const Bip85IndexOutOfRangeError()),
        );
        expect(
          () => checkPositiveHardenedU32(value),
          _throws(const Bip85IndexOutOfRangeError()),
        );
      }
      expect(
        () => checkPositiveHardenedU32(0),
        _throws(const Bip85ReservedIndexError()),
      );
    });

    for (final (check, limit) in [
      (checkDrngReadCount, maxSyncDrngReadBytes),
      (checkSyncDiceCount, maxSyncDiceRolls),
    ]) {
      test('read count permits 0 and $limit, rejects outside the range', () {
        check(0);
        check(limit);
        for (final value in [limit + 1, ...outOfRange]) {
          expect(
            () => check(value),
            _throws(const Bip85ReadLimitExceededError()),
          );
        }
      });
    }
  });

  group('enums and mnemonic', () {
    test('all protocol language codes and sentence delimiters', () {
      const languages = [
        Bip85Language.english,
        Bip85Language.japanese,
        Bip85Language.korean,
        Bip85Language.spanish,
        Bip85Language.simplifiedChinese,
        Bip85Language.traditionalChinese,
        Bip85Language.french,
        Bip85Language.italian,
        Bip85Language.czech,
        Bip85Language.portuguese,
      ];
      expect(Bip85Network.values, [Bip85Network.mainnet, Bip85Network.testnet]);
      expect(Bip85Language.values, hasLength(languages.length));
      for (var code = 0; code < languages.length; code++) {
        final language = languages[code];
        expect(language.bip85Code, code);
        expect(Bip85Language.fromBip85Code(code), language);
        expect(language.separator, code == 1 ? '\u3000' : ' ');
      }
      for (final code in [-1, 10, maxHardenedIndex]) {
        expect(
          () => Bip85Language.fromBip85Code(code),
          _throws(const Bip85InvalidLanguageError()),
        );
      }
    });

    test('all word counts and entropy lengths', () {
      const lengths = {12: 16, 15: 20, 18: 24, 21: 28, 24: 32};
      expect(Bip85WordCount.values, hasLength(lengths.length));
      for (final MapEntry(:key, :value) in lengths.entries) {
        final count = Bip85WordCount.fromWords(key);
        expect(count.words, key);
        expect(count.entropyBytes, value);
      }
      for (final value in [-1, 0, 11, 13, 25]) {
        expect(
          () => Bip85WordCount.fromWords(value),
          _throws(const Bip85InvalidWordCountError()),
        );
      }
    });

    test('all RSA/GPG subkey codes', () {
      const keys = [
        Bip85GpgSubKey.encryption,
        Bip85GpgSubKey.authentication,
        Bip85GpgSubKey.signature,
      ];
      expect(Bip85GpgSubKey.values, hasLength(keys.length));
      for (var code = 0; code < keys.length; code++) {
        expect(Bip85GpgSubKey.fromCode(code), keys[code]);
        expect(keys[code].code, code);
      }
      for (final code in [-1, 3, maxHardenedIndex]) {
        expect(
          () => Bip85GpgSubKey.fromCode(code),
          _throws(const Bip85InvalidGpgSubKeyError()),
        );
      }
    });

    test('Japanese preserves decomposed entries and U+3000 at each join', () {
      final words = List.filled(12, 'か\u3099');
      final mnemonic = Bip85Mnemonic(
        words: words,
        language: Bip85Language.japanese,
        wordCount: Bip85WordCount.words12,
      );
      expect(mnemonic.sentence, words.join('\u3000'));
      expect(mnemonic.sentence.split('\u3000'), words);
      expect(mnemonic.sentence, isNot(contains(' ')));
      expect(
        mnemonic.toString(),
        'Bip85Mnemonic([redacted], language: japanese, wordCount: 12)',
      );
    });

    test('defensive snapshot, equality, hash, and mismatch validation', () {
      final words = List.generate(12, (i) => 'synthetic-word-$i');
      Bip85Mnemonic build(
        List<String> words, {
        Bip85Language language = Bip85Language.english,
      }) => Bip85Mnemonic(
        words: words,
        language: language,
        wordCount: Bip85WordCount.words12,
      );
      final mnemonic = build(words);
      final same = build([...words]);
      final french = build(words, language: Bip85Language.french);
      expect(mnemonic.sentence, words.join(' '));
      words[0] = 'changed';
      expect(mnemonic.words.first, 'synthetic-word-0');
      expect(() => mnemonic.words[0] = words[0], throwsUnsupportedError);
      expect(mnemonic, same);
      expect(mnemonic.hashCode, same.hashCode);
      expect(mnemonic, isNot(build(words)));
      expect(mnemonic, isNot(french));
      expect(
        () => build(['synthetic']),
        _throws(const Bip85InvalidWordCountError()),
      );
    });
  });

  group('path grammar', () {
    test('rooted and application-relative hardening aliases canonicalize', () {
      final expected = Bip85Path.fromComponents(39, [0, 12, maxHardenedIndex]);
      for (final path in [
        "m/83696968'/39'/0'/12'/2147483647'",
        "m/83696968h/39H/0'/12h/2147483647H",
        "m/83696968H/39h/0H/12'/2147483647h",
        "39H/0h/12H/2147483647'",
      ]) {
        final parsed = Bip85Path.parse(path);
        expect(parsed, expected);
        expect(parsed.hashCode, expected.hashCode);
        expect(
          parsed.toCanonicalString(),
          "m/83696968'/39'/0'/12'/2147483647'",
        );
        expect(parsed.toString(), parsed.toCanonicalString());
      }
    });

    test('malformed ASCII grammar and parser errors never echo input', () {
      for (final path in [
        '',
        "00'/0'",
        "1'/01'",
        "1'/+1'",
        "1'/-1'",
        "1'/1.0'",
        "1'/１２'",
        "1'/١'",
        "1'/1’",
        "1'/ 1'",
        "1'/1' ",
        "1'/1'\n",
        "1'/1\n'",
        "1'//0'",
        "/1'/0'",
        "1'/0'/",
        "M/83696968'/1'/0'",
        "m//1'/0'",
        "m/83696968'//0'",
        "1'/h",
        "1'/0hh",
        "1'/synthetic-secret",
        "1'/00",
        "1'/+0",
        "1'/foo",
      ]) {
        expect(
          () => Bip85Path.parse(path),
          _throws(const Bip85InvalidPathError()),
        );
      }
    });

    test(
      'decimal no-suffix, overflow and invalid purpose are distinguished',
      () {
        for (final path in [
          "1'/0",
          "m/83696968/1'/0'",
          "1'/99999999999999999999999999",
        ]) {
          expect(
            () => Bip85Path.parse(path),
            _throws(const Bip85NonHardenedIndexError()),
          );
        }
        for (final digits in [
          '2147483648',
          '4294967296',
          '9007199254740992',
          '9223372036854775808',
          '18446744073709551616',
          '9' * 256,
        ]) {
          expect(
            () => Bip85Path.parse("0'/$digits'"),
            _throws(const Bip85IndexOutOfRangeError()),
          );
          expect(
            () => Bip85Path.parse("$digits'/0'"),
            _throws(const Bip85IndexOutOfRangeError()),
          );
        }
        for (final input in [
          "m/1608'/0'/7",
          "83696968'/39'/0'/12'/0'",
          "83696968h/1H/0'",
          "m/1'/synthetic-secret",
        ]) {
          expect(
            () => Bip85Path.parse(input),
            _throws(const Bip85InvalidPurposeError()),
          );
        }
        expect(
          Bip85Path.parse("m/83696968'/83696968'/0'"),
          Bip85Path.custom(83696968, [0]),
        );
      },
    );

    test('large slash input preserves empty and early component errors', () {
      final slashes = '/' * 100000;
      for (final input in ['m/', slashes, "m/$slashes", "2'/$slashes"]) {
        expect(
          () => Bip85Path.parse(input),
          _throws(const Bip85InvalidPathError()),
        );
      }
      expect(
        () => Bip85Path.parse("2'/0$slashes"),
        _throws(const Bip85NonHardenedIndexError()),
      );
    });

    test('classification only uses the immutable index snapshot', () {
      for (final application in [0, 2]) {
        final source = _ChangingIndices(1);
        final path = Bip85Path.fromComponents(application, source);
        expect(path.indices, [7]);
        expect(source.reads, 1);
        expect(() => path.indices[0] = 3, throwsUnsupportedError);
      }
      final oversized = _ChangingIndices(1000000);
      expect(
        () => Bip85Path.custom(0, oversized),
        _throws(const Bip85DepthOverflowError()),
      );
      expect(oversized.reads, 0);
    });

    test('custom application limits and defensive index snapshot', () {
      final input = [0, maxHardenedIndex];
      final custom = Bip85Path.custom(maxHardenedIndex, input);
      input[0] = 1;
      expect(custom, isA<Bip85CustomPath>());
      expect(custom.indices, [0, maxHardenedIndex]);
      expect(() => custom.indices[0] = 1, throwsUnsupportedError);
      expect(
        custom,
        Bip85Path.fromComponents(maxHardenedIndex, [0, maxHardenedIndex]),
      );
      expect(custom, isNot(Bip85Path.custom(maxHardenedIndex, input)));
      expect(custom, isNot(Bip85Path.custom(1608, [0, maxHardenedIndex])));
      expect(custom, isNot(Bip85Path.custom(maxHardenedIndex, [0])));
      final maxDepth = Bip85Path.custom(0, List.filled(253, 1));
      expect(Bip85Path.parse(maxDepth.toCanonicalString()), maxDepth);
      expect(
        () => Bip85Path.custom(0, []),
        _throws(const Bip85InvalidArityError()),
      );
      expect(
        () => Bip85Path.parse("1608'"),
        _throws(const Bip85InvalidArityError()),
      );
      expect(
        () => Bip85Path.parse("m/83696968'"),
        _throws(const Bip85InvalidArityError()),
      );
      expect(
        () => Bip85Path.custom(0, List.filled(254, 0)),
        _throws(const Bip85DepthOverflowError()),
      );
      expect(
        () => Bip85Path.parse("0'${"/0'" * 253}/bad"),
        _throws(const Bip85DepthOverflowError()),
      );
      expect(
        () => Bip85Path.custom(-1, [0]),
        _throws(const Bip85IndexOutOfRangeError()),
      );
      expect(
        () => Bip85Path.custom(0, [-1]),
        _throws(const Bip85IndexOutOfRangeError()),
      );
    });
  });

  group('official application classification', () {
    final examples = <(Bip85Path, String, List<int>, Matcher)>[
      (
        Bip85Path.wif(index: 0),
        "2'/0'",
        [0],
        isA<Bip85WifPath>().having((p) => p.index, 'index', 0),
      ),
      (
        Bip85Path.xprv(index: 1),
        "32'/1'",
        [1],
        isA<Bip85XprvPath>().having((p) => p.index, 'index', 1),
      ),
      (
        Bip85Path.bip39(
          language: Bip85Language.portuguese,
          wordCount: Bip85WordCount.words24,
          index: 2,
        ),
        "39'/9'/24'/2'",
        [9, 24, 2],
        isA<Bip85Bip39Path>()
            .having((p) => p.language, 'language', Bip85Language.portuguese)
            .having((p) => p.wordCount, 'wordCount', Bip85WordCount.words24)
            .having((p) => p.index, 'index', 2),
      ),
      (
        Bip85Path.dice(sides: 6, rolls: 10, index: 0),
        "89101'/6'/10'/0'",
        [6, 10, 0],
        isA<Bip85DicePath>()
            .having((p) => p.sides, 'sides', 6)
            .having((p) => p.rolls, 'rolls', 10)
            .having((p) => p.index, 'index', 0),
      ),
      (
        Bip85Path.nostr(identity: 1, index: 2),
        "128002'/1'/2'",
        [1, 2],
        isA<Bip85NostrPath>()
            .having((p) => p.identity, 'identity', 1)
            .having((p) => p.index, 'index', 2),
      ),
      (
        Bip85Path.hex(numBytes: 64, index: 0),
        "128169'/64'/0'",
        [64, 0],
        isA<Bip85HexPath>()
            .having((p) => p.numBytes, 'numBytes', 64)
            .having((p) => p.index, 'index', 0),
      ),
      (
        Bip85Path.passwordBase64(length: 21, index: 0),
        "707764'/21'/0'",
        [21, 0],
        isA<Bip85PasswordBase64Path>()
            .having((p) => p.length, 'length', 21)
            .having((p) => p.index, 'index', 0),
      ),
      (
        Bip85Path.passwordBase85(length: 12, index: 0),
        "707785'/12'/0'",
        [12, 0],
        isA<Bip85PasswordBase85Path>()
            .having((p) => p.length, 'length', 12)
            .having((p) => p.index, 'index', 0),
      ),
      (
        Bip85Path.rsa(keyBits: 2048, index: 0),
        "828365'/2048'/0'",
        [2048, 0],
        isA<Bip85RsaPath>()
            .having((p) => p.keyBits, 'keyBits', 2048)
            .having((p) => p.index, 'index', 0)
            .having((p) => p.gpgSubKey, 'gpgSubKey', isNull),
      ),
      (
        Bip85Path.rsa(
          keyBits: 0,
          index: maxHardenedIndex,
          gpgSubKey: Bip85GpgSubKey.signature,
        ),
        "828365'/0'/2147483647'/2'",
        [0, maxHardenedIndex, 2],
        isA<Bip85RsaPath>()
            .having((p) => p.keyBits, 'keyBits', 0)
            .having((p) => p.index, 'index', maxHardenedIndex)
            .having((p) => p.gpgSubKey, 'gpgSubKey', Bip85GpgSubKey.signature),
      ),
    ];
    for (final (factory, relative, indices, type) in examples) {
      test('factory, components, parser and subtype agree for $relative', () {
        final app = int.parse(relative.split("'").first);
        expect(factory.applicationNumber, app);
        expect(factory.indices, indices);
        expect(factory, type);
        final fromComponents = Bip85Path.fromComponents(app, indices);
        final parsed = Bip85Path.parse(relative);
        expect(parsed, type);
        expect(parsed, factory);
        expect(fromComponents, factory);
        expect(parsed.hashCode, factory.hashCode);
        expect(parsed.toCanonicalString(), "m/83696968'/$relative");
      });
    }
    for (final official in [
      2,
      32,
      39,
      89101,
      128002,
      128169,
      707764,
      707785,
      828365,
    ]) {
      test('$official never falls back to Custom', () {
        expect(
          () => Bip85Path.custom(official, [-1]),
          _throws(const Bip85ReservedApplicationNumberError()),
        );
        expect(
          () => Bip85Path.parse("$official'"),
          _throws(const Bip85InvalidArityError()),
        );
        expect(
          () => Bip85Path.fromComponents(official, [1, 1, 1, 1]),
          _throws(const Bip85InvalidArityError()),
        );
      });
    }

    test('overlong official and custom paths keep distinct errors', () {
      final indices = List.filled(254, 0)..[0] = 2147483648;
      expect(
        () => Bip85Path.fromComponents(2, indices),
        _throws(const Bip85InvalidArityError()),
      );
      expect(
        () => Bip85Path.fromComponents(0, indices),
        _throws(const Bip85DepthOverflowError()),
      );
      expect(
        () => Bip85Path.parse("2'${"/0'" * 253}/bad"),
        _throws(const Bip85InvalidArityError()),
      );
      expect(
        () => Bip85Path.parse("2'/2147483648'${"/0'" * 253}"),
        _throws(const Bip85IndexOutOfRangeError()),
      );
    });

    test('application-specific errors and pre-FFI numeric precedence', () {
      for (final (suffix, error) in <(String, Bip85Error)>[
        ("39'/10'/12'/0'", const Bip85InvalidLanguageError()),
        ("39'/0'/13'/0'", const Bip85InvalidWordCountError()),
        ("128169'/15'/0'", const Bip85InvalidLengthError()),
        ("128169'/65'/0'", const Bip85InvalidLengthError()),
        ("707764'/19'/0'", const Bip85InvalidLengthError()),
        ("707764'/87'/0'", const Bip85InvalidLengthError()),
        ("707785'/9'/0'", const Bip85InvalidLengthError()),
        ("707785'/81'/0'", const Bip85InvalidLengthError()),
        ("89101'/1'/1'/0'", const Bip85InvalidSidesError()),
        ("89101'/2'/0'/0'", const Bip85InvalidRollCountError()),
        ("828365'/2048'/0'/3'", const Bip85InvalidGpgSubKeyError()),
        ("128002'/0'/1'", const Bip85ReservedIndexError()),
        ("128002'/1'/0'", const Bip85ReservedIndexError()),
        ("128002'/0'/0'", const Bip85ReservedIndexError()),
        ("128002'/0'/2147483648'", const Bip85IndexOutOfRangeError()),
      ]) {
        expect(() => Bip85Path.parse(suffix), _throws(error));
      }
      expect(
        () => Bip85Path.hex(numBytes: -1, index: 0),
        _throws(const Bip85IndexOutOfRangeError()),
      );
      expect(
        () => Bip85Path.passwordBase64(length: 87, index: 0),
        _throws(const Bip85InvalidLengthError()),
      );
      expect(
        () => Bip85Path.passwordBase85(length: 9, index: 0),
        _throws(const Bip85InvalidLengthError()),
      );
      expect(
        () => Bip85Path.nostr(identity: 0, index: 1),
        _throws(const Bip85ReservedIndexError()),
      );
      expect(
        () => Bip85Path.nostr(identity: 0, index: -1),
        _throws(const Bip85IndexOutOfRangeError()),
      );
      expect(
        () => Bip85Path.dice(sides: 1, rolls: 1, index: 0),
        _throws(const Bip85InvalidSidesError()),
      );
      expect(
        () => Bip85Path.dice(sides: 2, rolls: 0, index: 0),
        _throws(const Bip85InvalidRollCountError()),
      );
    });

    test('inclusive parameter endpoints and unaliased private numbers', () {
      for (final length in [16, 64]) {
        expect(Bip85Path.hex(numBytes: length, index: 0), isA<Bip85HexPath>());
      }
      for (final length in [20, 86]) {
        expect(
          Bip85Path.passwordBase64(length: length, index: 0),
          isA<Bip85PasswordBase64Path>(),
        );
      }
      for (final length in [10, 80]) {
        expect(
          Bip85Path.passwordBase85(length: length, index: 0),
          isA<Bip85PasswordBase85Path>(),
        );
      }
      for (final (identity, index) in [
        (1, 1),
        (1, 2),
        (2, 1),
        (maxHardenedIndex, maxHardenedIndex),
      ]) {
        expect(
          Bip85Path.nostr(identity: identity, index: index),
          isA<Bip85NostrPath>(),
        );
      }
      for (final sides in [
        2,
        3,
        4,
        255,
        256,
        257,
        65535,
        65536,
        1073741824,
        maxHardenedIndex,
      ]) {
        // The synchronous limit is not a grammar rule for streamed dice.
        expect(
          Bip85Path.dice(sides: sides, rolls: maxHardenedIndex, index: 0),
          isA<Bip85DicePath>(),
        );
      }
      expect(
        Bip85Path.rsa(keyBits: maxHardenedIndex, index: 0),
        isA<Bip85RsaPath>(),
      );
      for (final application in [0, 1608, 9000]) {
        expect(
          Bip85Path.parse("$application'/0'"),
          Bip85Path.custom(application, [0]),
        );
      }
    });
  });

  group('output redaction', () {
    const sentinel = 'synthetic-secret';
    final mnemonic = Bip85Mnemonic(
      words: List.filled(12, sentinel),
      language: Bip85Language.english,
      wordCount: Bip85WordCount.words12,
    );
    final rolls = Uint32List.fromList([2147483646, 257]);
    final entropy = Uint8List.fromList(List.filled(64, 237));
    final outputs = <(Bip85Output, Object, String)>[
      (
        Bip85MnemonicOutput(mnemonic),
        mnemonic,
        'Bip85MnemonicOutput([redacted])',
      ),
      (const Bip85WifOutput(sentinel), sentinel, 'Bip85WifOutput([redacted])'),
      (
        const Bip85XprvOutput(sentinel),
        sentinel,
        'Bip85XprvOutput([redacted])',
      ),
      (const Bip85HexOutput(sentinel), sentinel, 'Bip85HexOutput([redacted])'),
      (
        const Bip85PasswordBase64Output(sentinel),
        sentinel,
        'Bip85PasswordBase64Output([redacted])',
      ),
      (
        const Bip85PasswordBase85Output(sentinel),
        sentinel,
        'Bip85PasswordBase85Output([redacted])',
      ),
      (
        const Bip85NostrOutput(sentinel),
        sentinel,
        'Bip85NostrOutput([redacted])',
      ),
      (Bip85DiceOutput(rolls), rolls, 'Bip85DiceOutput([redacted])'),
      (
        Bip85CustomEntropyOutput(entropy),
        entropy,
        'Bip85CustomEntropyOutput([redacted 64 bytes])',
      ),
    ];
    for (final (output, value, display) in outputs) {
      test(display, () {
        final Object actual = switch (output) {
          Bip85MnemonicOutput(:final mnemonic) => mnemonic,
          Bip85WifOutput(:final wif) => wif,
          Bip85XprvOutput(:final xprv) => xprv,
          Bip85HexOutput(:final hex) => hex,
          Bip85PasswordBase64Output(:final password) => password,
          Bip85PasswordBase85Output(:final password) => password,
          Bip85NostrOutput(:final nsec) => nsec,
          Bip85DiceOutput(:final rolls) => rolls,
          Bip85CustomEntropyOutput(:final entropy) => entropy,
        };
        expect(actual, same(value));
        expect(output.toString(), display);
        expect(
          output.toString(),
          isNot(contains(RegExp('$sentinel|2147483646|237'))),
        );
      });
    }
    test('custom entropy takes exactly 64 bytes and can be wiped in place', () {
      for (final length in [0, 2, 63, 65]) {
        expect(
          () => Bip85CustomEntropyOutput(Uint8List(length)),
          _throws(const Bip85InvalidLengthError()),
        );
      }
      final bytes = Uint8List(64)..[0] = 1;
      final output = Bip85CustomEntropyOutput(bytes);
      final copy = Bip85CustomEntropyOutput(Uint8List.fromList(bytes));
      expect(output, copy);
      expect(output.hashCode, copy.hashCode);
      bytes.fillRange(0, bytes.length, 0);
      expect(output, isNot(copy));
      expect(output.entropy, everyElement(0));
    });

    test('mnemonic sentence is opt-in, not part of diagnostics', () {
      expect(mnemonic.sentence, contains(sentinel));
      expect(mnemonic.toString(), isNot(contains(sentinel)));
      expect(
        mnemonic.toString(),
        'Bip85Mnemonic([redacted], language: english, wordCount: 12)',
      );
    });
  });
}

final class _ChangingIndices extends ListBase<int> {
  final int _length;
  int reads = 0;

  _ChangingIndices(this._length);

  @override
  int get length => _length;

  @override
  set length(int value) => throw UnsupportedError('Fixed length');

  @override
  int operator [](int index) => reads++ == 0 ? 7 : -1;

  @override
  void operator []=(int index, int value) =>
      throw UnsupportedError('Read only');
}
