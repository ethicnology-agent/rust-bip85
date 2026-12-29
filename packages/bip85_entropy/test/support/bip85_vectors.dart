import 'dart:typed_data';

import 'package:bip85_entropy/bip85_entropy.dart';

import 'bip85_fixtures.dart';

// The same cases run as native tests and in both compiled Web backends.
final bip85Vectors = <String, void Function()>{
  'invalid root size is rejected before path validation and the bridge': () {
    for (final xprv in ['', 'x' * 10000]) {
      final path = Bip85Path.parse("0'/0'");
      for (final operation in <Object? Function()>[
        () => Bip85.deriveEntropy(xprv: xprv, path: path),
        () => Bip85.openDrng(xprv: xprv, path: path),
        () => Bip85.derive(xprv: xprv, path: path),
        () => Bip85.deriveFromPath(xprv: xprv, path: 'invalid'),
        () => Bip85.deriveMnemonic(
          xprv: xprv,
          language: Bip85Language.english,
          wordCount: Bip85WordCount.words12,
          index: -1,
        ),
        () => Bip85.deriveWif(xprv: xprv, index: -1),
        () => Bip85.deriveXprv(xprv: xprv, index: -1),
        () => Bip85.deriveHex(xprv: xprv, numBytes: 0, index: 0),
        () => Bip85.derivePasswordBase64(xprv: xprv, length: 0, index: 0),
        () => Bip85.derivePasswordBase85(xprv: xprv, length: 0, index: 0),
        () => Bip85.deriveNostr(xprv: xprv, identity: 0, index: 0),
        () => Bip85.deriveNostrBytes(xprv: xprv, identity: 0, index: 0),
        () => Bip85.deriveDice(xprv: xprv, sides: 0, rolls: 1, index: 0),
        () => Bip85.openDice(xprv: xprv, sides: 0, rolls: 1, index: 0),
      ]) {
        _throwsCode(operation, 'InvalidRootKey');
      }
    }
  },
  'root parsing errors precede invalid paths and application errors': () {
    for (final (root, code) in [
      ('invalid-test-root', 'InvalidRootKey'),
      (publicRootFixture, 'UnsupportedKeyVersion'),
      (badFingerprintFixture, 'InvalidMasterKeyMetadata'),
      (badChildFixture, 'InvalidMasterKeyMetadata'),
    ]) {
      _throwsCode(
        () => Bip85.deriveHex(xprv: root, numBytes: 15, index: 0),
        code,
      );
      _throwsCode(
        () => Bip85.deriveFromPath(xprv: root, path: 'invalid'),
        code,
      );
      _throwsCode(
        () => Bip85.derive(
          xprv: root,
          path: Bip85Path.rsa(keyBits: 4096, index: 0),
        ),
        code,
      );
      _throwsCode(
        () => Bip85.deriveDice(xprv: root, sides: 2, rolls: 70000, index: 0),
        code,
      );
    }
  },
  'raw entropy and the 80 + 25 byte DRNG stream': () {
    final path = Bip85Path.parse("m/83696968'/0'/0'");
    final entropy = Bip85.deriveEntropy(xprv: rootFixture, path: path);
    _equal(_hex(entropy), entropyFixtures[0]);
    _equal(
      _hex(
        Bip85.deriveEntropy(xprv: rootFixture, path: Bip85Path.parse("0'/1'")),
      ),
      entropyFixtures[1],
    );
    _equal(
      Bip85.derive(xprv: rootFixture, path: path),
      Bip85CustomEntropyOutput(entropy),
    );
    final reader = Bip85.openDrng(xprv: rootFixture, path: path);
    final whole = Bip85.openDrng(xprv: rootFixture, path: path);
    try {
      _equal(reader.isDisposed, false);
      final first = reader.read(7);
      _equal(reader.read(0).isEmpty, true);
      _throwsCode(
        () => reader.read(Bip85.maxSyncDrngReadBytes + 1),
        'ReadLimitExceeded',
      );
      _throwsCode(() => reader.read(-1), 'ReadLimitExceeded');
      _equal(_hex([...first, ...reader.read(73)]), entropyFixtures[2]);
      _equal(_hex(whole.read(80)), entropyFixtures[2]);
      _equal(
        _hex(reader.read(25)),
        'cd2dddaf1883f4e962abf4fb4b31cd28d5cf6b14f6ddcc9c19',
      );
      final maxRead = whole.read(Bip85.maxSyncDrngReadBytes);
      _equal(maxRead.length, Bip85.maxSyncDrngReadBytes);
      _equal(
        _hex(maxRead.take(25)),
        'cd2dddaf1883f4e962abf4fb4b31cd28d5cf6b14f6ddcc9c19',
      );
    } finally {
      reader.dispose();
      whole.dispose();
    }
    reader.dispose();
    _equal(reader.isDisposed, true);
    _throwsCode(() => reader.read(0), 'DisposedHandle');
    _throwsCode(() => reader.read(-1), 'DisposedHandle');
    _throwsCode(
      () => reader.read(Bip85.maxSyncDrngReadBytes + 1),
      'DisposedHandle',
    );
  },
  'BIP-39 word counts and localized word lists': () {
    for (final count in Bip85WordCount.values) {
      final expected = mnemonicLengthFixtures[count.index];
      final output = Bip85.deriveMnemonic(
        xprv: rootFixture,
        language: Bip85Language.english,
        wordCount: count,
        index: 0,
      );
      _equal(output.wordCount, count);
      _equal(output.words.length, count.words);
      _equal(output.sentence, expected);
      const entropyPrefixes = {
        Bip85WordCount.words12: '6250b68daf746d12a24d58b4787a714b',
        Bip85WordCount.words18:
            '938033ed8b12698449d4bbca3c853c66b293ea1b1ce9d9dc',
        Bip85WordCount.words24:
            'ae131e2312cdc61331542efe0d1077bac5ea803adf24b313a4f0e48e9c51f37f',
      };
      if (entropyPrefixes[count] case final prefix?) {
        final entropy = Bip85.deriveEntropy(
          xprv: rootFixture,
          path: Bip85Path.bip39(
            language: Bip85Language.english,
            wordCount: count,
            index: 0,
          ),
        );
        _equal(_hex(entropy.take(count.entropyBytes)), prefix);
      }
    }
    for (final language in Bip85Language.values) {
      final expected = mnemonicLanguageFixtures[language.bip85Code];
      final output = Bip85.deriveMnemonic(
        xprv: rootFixture,
        language: language,
        wordCount: Bip85WordCount.words12,
        index: 0,
      );
      _equal(output.language, language);
      _equal(output.words.join(' '), expected);
      _equal(
        output.sentence,
        language == Bip85Language.japanese
            ? expected.replaceAll(' ', '\u3000')
            : expected,
      );
      _equal(
        Bip85.deriveFromPath(
          xprv: rootFixture,
          path: "39'/${language.bip85Code}'/12'/0'",
        ),
        Bip85MnemonicOutput(output),
      );
      _redacted(output, output.words.first);
    }
  },
  'WIF and XPRV preserve the root network and support recursive derivation':
      () {
        _equal(Bip85.deriveWif(xprv: rootFixture, index: 0), wifFixture);
        _equal(
          Bip85.deriveWif(xprv: testnetRootFixture, index: 0),
          'cRLuXpEtagka2NVmVtg6pcSdUFHp9pqkhCQSweYhQUWMwkdaaVsk',
        );
        _equal(Bip85.deriveXprv(xprv: rootFixture, index: 0), xprvFixture);
        final testnet = Bip85.deriveXprv(xprv: testnetRootFixture, index: 0);
        _equal(
          testnet,
          'tprv8ZgxMBicQKsPdh5yFmJBEQgjf3oaE8YyyEgS7CnEHXyPe9eGtubocMTq2BdvXjP6E9smCHogUm5ywmbfWPPhpVS3tM2MZbTaCPoTB1Yq51L',
        );
        for (final root in [xprvFixture, testnet]) {
          _equal(
            _hex(
              Bip85.deriveEntropy(xprv: root, path: Bip85Path.parse("0'/0'")),
            ),
            '3e907835cbdc9c36cc690b6025ff494291722f4015133a654e770158756b97a39cb16ef836830c44668bd89477326f6348744b90b89954132c5c2eb42d135263',
          );
        }
      },
  'root metadata and depth boundaries are enforced across the bridge': () {
    final path = Bip85Path.parse("0'/0'");
    for (final root in [badFingerprintFixture, badChildFixture]) {
      _throwsCode(
        () => Bip85.deriveEntropy(xprv: root, path: path),
        'InvalidMasterKeyMetadata',
      );
    }
    _throwsCode(
      () => Bip85.deriveEntropy(xprv: 'invalid-test-root', path: path),
      'InvalidRootKey',
    );
    for (var i = 0; i < depthFixtures.length; i++) {
      for (var params = 1; params <= 3; params++) {
        final path = Bip85Path.custom(0, List.filled(params, 0));
        final root = depthFixtures[i];
        if (250 + i + 2 + params <= 255) {
          _equal(
            _hex(Bip85.deriveEntropy(xprv: root, path: path)),
            _hex(Bip85.deriveEntropy(xprv: rootFixture, path: path)),
          );
        } else {
          _throwsCode(
            () => Bip85.deriveEntropy(xprv: root, path: path),
            'DepthOverflow',
          );
        }
      }
    }
  },
  'HEX, RFC 4648 Base64 and RFC 1924 Base85 vectors and bounds': () {
    for (final (length, expected) in hexFixtures) {
      _equal(
        Bip85.deriveHex(xprv: rootFixture, numBytes: length, index: 0),
        expected,
      );
    }
    for (final (length, expected) in base64Fixtures) {
      _equal(
        Bip85.derivePasswordBase64(xprv: rootFixture, length: length, index: 0),
        expected,
      );
    }
    for (final (length, expected) in base85Fixtures) {
      _equal(
        Bip85.derivePasswordBase85(xprv: rootFixture, length: length, index: 0),
        expected,
      );
    }
    for (final length in [15, 65]) {
      _throwsCode(
        () => Bip85.deriveHex(xprv: rootFixture, numBytes: length, index: 0),
        'InvalidLength',
      );
    }
    for (final length in [19, 87]) {
      _throwsCode(
        () => Bip85.derivePasswordBase64(
          xprv: rootFixture,
          length: length,
          index: 0,
        ),
        'InvalidLength',
      );
    }
    for (final length in [9, 81]) {
      _throwsCode(
        () => Bip85.derivePasswordBase85(
          xprv: rootFixture,
          length: length,
          index: 0,
        ),
        'InvalidLength',
      );
    }
  },
  'dice vector, boundary sampling, and chunked exhaustion': () {
    final official = Bip85.deriveFromPath(
      xprv: rootFixture,
      path: "89101'/6'/10'/0'",
    );
    _equal(
      official,
      Bip85DiceOutput(Uint32List.fromList([1, 0, 0, 2, 0, 1, 5, 5, 2, 4])),
    );
    const fixtures = {
      2: [1, 0, 1, 0],
      3: [0, 0, 2, 1],
      4: [2, 3, 3, 1],
      255: [123, 251, 34, 225],
      256: [176, 134, 121, 255],
      257: [147, 63, 143, 225],
      65535: [61345, 8431, 56785, 32202],
      65536: [61064, 51703, 8129, 32996],
      1073741824: [39496182, 194462236, 688091514, 404380626],
      2147483647: [819746439, 193781941, 1492763222, 87536107],
    };
    for (final entry in fixtures.entries) {
      final sides = entry.key;
      final whole = Bip85.deriveDice(
        xprv: rootFixture,
        sides: sides,
        rolls: 13,
        index: 0,
      );
      _equal(whole.length, 13);
      _equal(whole.take(4).join(','), entry.value.join(','));
      _equal(whole.every((roll) => roll >= 0 && roll < sides), true);
      final reader = Bip85.openDice(
        xprv: rootFixture,
        sides: sides,
        rolls: 13,
        index: 0,
      );
      try {
        _equal(reader.isDisposed, false);
        _equal(reader.isExhausted, false);
        _equal(reader.readRolls(0).isEmpty, true);
        _equal(reader.remainingRolls, 13);
        final first = reader.readRolls(4);
        _equal(reader.remainingRolls, 9);
        _equal([...first, ...reader.readRolls(10)].join(','), whole.join(','));
        _equal(reader.isExhausted, true);
        _equal(reader.remainingRolls, 0);
        _equal(reader.readRolls(1).isEmpty, true);
        _equal(reader.readRolls(0).isEmpty, true);
      } finally {
        reader.dispose();
      }
      reader.dispose();
      _equal(reader.isDisposed, true);
      _throwsCode(() => reader.readRolls(0), 'DisposedHandle');
      _throwsCode(() => reader.isExhausted, 'DisposedHandle');
      _throwsCode(() => reader.remainingRolls, 'DisposedHandle');
    }
  },
  'dice allocation limits reject rather than truncate': () {
    const cap = Bip85.maxSyncDiceRolls;
    _equal(
      Bip85.deriveDice(
        xprv: rootFixture,
        sides: 2,
        rolls: cap,
        index: 0,
      ).length,
      cap,
    );
    _throwsCode(
      () => Bip85.deriveDice(
        xprv: rootFixture,
        sides: 2,
        rolls: cap + 1,
        index: 0,
      ),
      'RollCountExceedsSyncLimit',
    );
    final reader = Bip85.openDice(
      xprv: rootFixture,
      sides: 2,
      rolls: cap + 1,
      index: 0,
    );
    try {
      _throwsCode(() => reader.readRolls(cap + 1), 'ReadLimitExceeded');
      _equal(reader.remainingRolls, cap + 1);
      _equal(reader.readRolls(cap).length, cap);
      _equal(reader.readRolls(2).length, 1);
      _equal(reader.isExhausted, true);
    } finally {
      reader.dispose();
    }
  },
  'RSA/GPG accepts raw entropy and DRNG, never a formatted key': () {
    final streams = <String>{};
    for (final key in [null, ...Bip85GpgSubKey.values]) {
      final path = Bip85Path.rsa(keyBits: 4096, index: 0, gpgSubKey: key);
      _throwsCode(
        () => Bip85.derive(xprv: rootFixture, path: path),
        'DrngOnlyApplication',
      );
      _equal(Bip85.deriveEntropy(xprv: rootFixture, path: path).length, 64);
      final reader = Bip85.openDrng(xprv: rootFixture, path: path);
      try {
        final bytes = reader.read(64);
        _equal(bytes.length, 64);
        _equal(streams.add(_hex(bytes)), true);
      } finally {
        reader.dispose();
      }
    }
    _equal(Bip85.gpgCreationTimestamp, 1231006505);
  },
  'RSA and RSA-GPG entropy and DRNG match the Rust fixtures': () {
    for (final (encoded, entropy, stream) in [
      (
        "828365'/4096'/0'",
        '12a499947a142ee3ede9c0960061383f2564b5cc569327d0dd22f7887094676f2e5d5785cd4eb683990d12209ebf6f39a5c1b5e217ea66710260e99fbe4b2be3',
        '6e1f47ee8ac4145a0e2ff0a0fbe8ee271ab9a351a4c8c6e039d0b50f592204a399862a637c3ee3bcff64f8ed6be76af611a3aa4de534c63a68fe73975e202a48',
      ),
      (
        "828365'/4096'/0'/0'",
        'c68d6242e4c696ab0b3171101db65dd51bf20d7f8bb95b9aba14bb509cd04dbc1901219ed5753b2eb12fd2a9f777d12f41dde619aaa8ca5616db21ba5eb2bfea',
        '8a7b749777f053c54d60f2216bc132d0507d2b54518858f531ead186d58317b98c2d18312692fc3fda97f7b40c66fd934dbd1f0a8de8a8858d01fb5f49e1c97b',
      ),
    ]) {
      final path = Bip85Path.parse(encoded);
      _equal(_hex(Bip85.deriveEntropy(xprv: rootFixture, path: path)), entropy);
      final reader = Bip85.openDrng(xprv: rootFixture, path: path);
      try {
        _equal(_hex(reader.read(64)), stream);
      } finally {
        reader.dispose();
      }
    }
  },
  'Nostr official vectors, raw scalars and Bech32 nsec encoding': () {
    for (final (i, (identity, index)) in [(1, 1), (1, 2), (2, 1)].indexed) {
      final (hex, nsec) = nostrFixtures[i];
      _equal(
        Bip85.deriveNostr(xprv: rootFixture, identity: identity, index: index),
        nsec,
      );
      final key = Bip85.deriveNostrBytes(
        xprv: rootFixture,
        identity: identity,
        index: index,
      );
      _equal(_hex(key), hex);
      _equal(Bip85.nsecEncode(keyBytes: key), nsec);
    }
    for (final (identity, index) in [(0, 1), (1, 0), (0, 0)]) {
      _throwsCode(
        () => Bip85.deriveNostr(
          xprv: rootFixture,
          identity: identity,
          index: index,
        ),
        'ReservedIndex',
      );
      _throwsCode(
        () => Bip85.deriveNostrBytes(
          xprv: rootFixture,
          identity: identity,
          index: index,
        ),
        'ReservedIndex',
      );
    }
    for (final length in [0, 31, 33]) {
      _throwsCode(
        () => Bip85.nsecEncode(keyBytes: Uint8List(length)),
        'InvalidLength',
      );
    }
    for (final bytes in [
      Uint8List(32),
      Uint8List.fromList(List.filled(32, 255)),
    ]) {
      _throwsCode(() => Bip85.nsecEncode(keyBytes: bytes), 'InvalidScalar');
    }
  },
  'invalid official paths and out-of-range indices never reach the wire': () {
    for (final (path, code) in [
      ("83696968'/39'/0'/12'/0'", 'InvalidPurpose'),
      ("2'/0'/0'", 'InvalidArity'),
      ("32'/0'/0'", 'InvalidArity'),
      ("39'/10'/12'/0'", 'InvalidLanguage'),
      ("128169'/15'/0'", 'InvalidLength'),
      ("707764'/19'/0'", 'InvalidLength'),
      ("707785'/9'/0'", 'InvalidLength'),
      ("89101'/1'/1'/0'", 'InvalidSides'),
      ("128002'/0'/1'", 'ReservedIndex'),
      ("828365'/4096'/0'/3'", 'InvalidGpgSubKey'),
    ]) {
      _throwsCode(
        () => Bip85.deriveFromPath(xprv: rootFixture, path: path),
        code,
      );
    }
    for (final invalid in [-1, 2147483648, 4294967296, 9007199254740992]) {
      _throwsCode(
        () => Bip85.deriveWif(xprv: rootFixture, index: invalid),
        'IndexOutOfRange',
      );
      _throwsCode(
        () => Bip85.deriveNostr(xprv: rootFixture, identity: invalid, index: 1),
        'IndexOutOfRange',
      );
    }
    _equal(Bip85.deriveWif(xprv: rootFixture, index: 2147483647).length, 52);
  },
  'all secret output variants have redacted rendering and value equality': () {
    for (final (path, secret) in [
      ("0'/0'", '[239, 236'),
      ("2'/0'", wifFixture),
      ("32'/0'", xprvFixture),
      ("39'/0'/12'/0'", 'girl mad'),
      ("128169'/16'/0'", '3c678a76'),
      ("707764'/21'/0'", 'dKLoep'),
      ("707785'/12'/0'", '_s`{TW'),
      ("89101'/6'/10'/0'", '[1, 0, 0'),
      ("128002'/1'/1'", 'nsec1la'),
    ]) {
      final output = Bip85.deriveFromPath(xprv: rootFixture, path: path);
      final same = Bip85.deriveFromPath(xprv: rootFixture, path: path);
      _redacted(output, secret);
      _equal(output, same);
      _equal(output.hashCode, same.hashCode);
    }
    final bytes = Uint8List(64)..[0] = 1;
    final output = Bip85CustomEntropyOutput(bytes);
    _equal(output, Bip85CustomEntropyOutput(Uint8List(64)..[0] = 1));
    _equal(output == Bip85CustomEntropyOutput(Uint8List(64)..[0] = 2), false);
    _throwsCode(() => Bip85CustomEntropyOutput(Uint8List(2)), 'InvalidLength');
  },
};

void checkNotInitialized() {
  _throwsCode(
    () => Bip85.deriveWif(xprv: rootFixture, index: 0),
    'NotInitialized',
  );
  _throwsCode(
    () => Bip85.deriveFromPath(xprv: rootFixture, path: 'invalid'),
    'NotInitialized',
  );
}

String _hex(Iterable<int> bytes) =>
    bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

void _equal(Object? actual, Object? expected) {
  if (actual != expected) throw StateError('BIP-85 vector mismatch');
}

void _redacted(Object value, String secret) {
  final rendered = value.toString();
  if (!rendered.contains('[redacted') || rendered.contains(secret)) {
    throw StateError('BIP-85 secret was not redacted');
  }
}

void _throwsCode(Object? Function() operation, String code) {
  try {
    operation();
  } on Bip85Exception catch (error) {
    if (error.code == code && error.toString() == 'Bip85Exception($code)')
      return;
    throw StateError('Expected BIP-85 error $code');
  }
  throw StateError('Missing BIP-85 error $code');
}
