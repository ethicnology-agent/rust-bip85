import 'dart:isolate';

import 'package:bip85_entropy/bip85_entropy.dart';
import 'package:test/test.dart';

import 'support/bip85_fixtures.dart';
import 'support/bip85_vectors.dart';

void main() {
  test('initializes only on demand and shares concurrent attempts', () async {
    checkNotInitialized();
    final initial = Bip85.init();
    expect(Bip85.init(), same(initial));
    final ignored = Uri.parse('./ignored_bg.wasm');
    expect(Bip85.init(wasmUri: ignored), same(initial));
    await initial;
    expect(Bip85.init(), same(initial));
    expect(
      Bip85.init(wasmUri: ignored, allowCrossOriginWasm: true),
      same(initial),
    );
  });

  test('a new isolate initializes and derives vectors independently', () async {
    await Bip85.init();
    final derived = await Isolate.run(() async {
      checkNotInitialized();
      await Bip85.init();
      return (
        Bip85.deriveWif(xprv: rootFixture, index: 0),
        Bip85.deriveXprv(xprv: rootFixture, index: 0),
      );
    });
    expect(derived == (wifFixture, xprvFixture), isTrue);
  });

  group('BIP-85 through Native Assets', () {
    setUpAll(Bip85.init);
    for (final entry in bip85Vectors.entries) {
      test(entry.key, entry.value);
    }
  });
}
