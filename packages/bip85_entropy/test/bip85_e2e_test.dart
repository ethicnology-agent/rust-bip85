import 'package:bip85_entropy/bip85_entropy.dart';
import 'package:test/test.dart';

import 'support/bip85_vectors.dart';

void main() {
  test('initializes only on demand and shares concurrent attempts', () async {
    checkNotInitialized();
    final initial = Bip85.init();
    expect(Bip85.init(), same(initial));
    final conflict = () => Bip85.init(wasmUri: Uri.parse('./other_bg.wasm'));
    const conflicting = Bip85Exception(Bip85ConflictingInitError());
    expect(conflict, throwsA(conflicting));
    await initial;
    expect(Bip85.init(), same(initial));
    expect(conflict, throwsA(conflicting));
  });

  group('BIP-85 through Native Assets', () {
    setUpAll(Bip85.init);
    for (final entry in bip85Vectors.entries) {
      test(entry.key, entry.value);
    }
  });
}
