import 'package:bip85_entropy/bip85_entropy.dart';
import 'package:bip85_entropy/src/frb_generated/frb_generated.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge.dart';
import 'package:test/test.dart';

import 'support/bip85_fixtures.dart';

final class _PanickingBridge implements RustLibApi {
  int calls = 0;

  @override
  String crateApiDeriveWif({required String root, required int index}) {
    calls++;
    throw PanicException('synthetic panic detail');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'the facade validates before calling the bridge and masks panics',
    () async {
      await Bip85.init();
      RustLib.dispose();
      final bridge = _PanickingBridge();
      RustLib.initMock(api: bridge);
      addTearDown(RustLib.dispose);

      for (final root in ['', 'x' * 10000]) {
        expect(
          () => Bip85.deriveWif(xprv: root, index: 0),
          throwsA(const Bip85Exception(Bip85InvalidRootKeyError())),
        );
      }
      expect(bridge.calls, 0);
      expect(
        () => Bip85.deriveWif(xprv: rootFixture, index: 0),
        throwsA(
          isA<Bip85Exception>()
              .having(
                (error) => error.error,
                'error',
                isA<Bip85HandlePoisonedError>(),
              )
              .having(
                (error) => error.toString(),
                'message',
                'Bip85Exception(HandlePoisoned)',
              ),
        ),
      );
      expect(bridge.calls, 1);
    },
  );
}
