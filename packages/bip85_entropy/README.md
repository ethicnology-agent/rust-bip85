# bip85_entropy

Dart bindings (no Flutter SDK dependency) for deterministic entropy from a BIP-32 extended private key, following [BIP-85 v2.1.1](https://github.com/bitcoin/bips/blob/79c931ea/bip-0085.mediawiki). See the [migration section](#migrating-to-210) when upgrading from `bip85_entropy` 1.0.3 or the legacy Cargokit plugin.

## Requirements and architecture

- Dart SDK `^3.14.0` for `DynamicLibrary.codeAsset`; no Flutter SDK dependency. Use the handwritten `Bip85` facade rather than importing generated bindings.
- The bridge-free Rust core (`crates/bip85`) links C `libsecp256k1` via `rust-bitcoin`. A thin `flutter_rust_bridge` adapter (`crates/bip85-ffi`) connects the Dart facade to the core. If your workspace uses more than one FRB binding, keep the runtime, hooks, Rust bridge and code generator at exactly `2.13.0`.
- Dart Native Build Hooks build on Android, iOS, Linux, macOS and Windows. Install the pinned Rust toolchain from `rust-toolchain.toml` and the native compiler for your target. `hook/build.dart` runs Cargo with `--locked` against the Git/path workspace or the archive's `rust/` workspace. It downloads no prebuilt native binaries. Offline Cargo builds require a consumer-configured cache or vendor source.
- Web builds (`dart2js` and `dart2wasm`) load the same Rust core as single-threaded Wasm. The bridge does not require `SharedArrayBuffer` or COOP/COEP headers, and it does not fall back to JavaScript crypto.

## Usage

Add `bip85_entropy: ^2.1.0` to your dependencies. In **every** Dart isolate, including background isolates and WorkManager entry points, await `Bip85.init()` before using synchronous `Bip85` methods.

```dart
import 'dart:typed_data';

import 'package:bip85_entropy/bip85_entropy.dart';

Future<Uint8List> deriveRawEntropy(String encodedRoot) async {
  await Bip85.init();
  return Bip85.deriveEntropy(
    xprv: encodedRoot,
    path: Bip85Path.parse("m/83696968'/0'/0'"),
  );
}
```

`Bip85.derive` accepts a typed path, and `Bip85.deriveFromPath` accepts a path string. Both return a sealed `Bip85Output`; match its variant instead of treating every result as a string. For BIP-39, `Bip85Mnemonic` exposes `words`, `sentence`, `language`, and `wordCount`; it doesn't retain raw entropy. Japanese sentences join words with `\u3000` (U+3000), not the U+0020 separator used by `bipsea`. Use `deriveEntropy` for the raw 64 bytes from any valid path, or `openDrng` for a continuous stream. Dispose of DRNG and dice readers after use.

### Web setup

Serve matching `bip85_ffi.js` and `bip85_ffi_bg.wasm` from the same directory, with the Wasm file served as `application/wasm`. Use the artifacts and SHA-256 checksums from the same revision as the Dart package. The loader resolves `wasmUri` (default `./bip85_ffi_bg.wasm`) against `document.baseURI`, and resolves the matching JavaScript glue alongside it. The resolved HTTP(S) Wasm URI cannot contain credentials, a query, or a fragment and must name a non-empty `*_bg.wasm` stem.

The resolved URI must match `window.location.origin` by default, even if `<base href>` points to another origin. Each asset is fetched once when needed, with `redirect: 'error'`: HTTP redirects are rejected. Set `allowCrossOriginWasm: true` only for a trusted origin serving both artifacts. Both the `.js` and `.wasm` responses must include CORS headers, and each response must come from its requested origin. Native builds ignore both Web options.

The verified JavaScript glue runs from a temporary Blob URL, revoked immediately after evaluation. If you enforce a strict Content Security Policy, allow `blob:` in `script-src` alongside `'wasm-unsafe-eval'` for WebAssembly compilation.

Concurrent and repeated calls must use the same resolved URI and cross-origin flag. If the Wasm fetch fails after the glue loads, retry with the same options. The loader rejects a pre-existing `window.bip85_entropy_wasm_bindgen` property, even if its value is `null` or `undefined`. If the loader's own initializer is replaced or deleted and that change is detected during initialization or retry, initialization fails permanently until the page reloads. A Web Worker has no `window`/`document` and cannot use this loader. After a DDC hot restart, reload the page before initializing again: an existing glue initializer is not assumed to belong to the restarted Dart code.

```dart
import 'package:bip85_entropy/bip85_entropy.dart';

Future<void> initializeBip85() => Bip85.init(
  wasmUri: Uri.parse('/assets/bip85/bip85_ffi_bg.wasm'),
);
```

To reproduce CI's path-remapped bridge files from the same revision, install the pinned Rust toolchain, the `wasm32-unknown-unknown` Rust target, Python 3, and Clang 14 with LLVM's `llvm-ar-14`. From the repository root, run:

```sh
./tools/verify_wasm_reproducibility.sh /path/to/empty-scratch /path/to/artifacts
```

From the downloaded package root, run the archived script instead:

```sh
./rust/tools/verify_wasm_reproducibility.sh /path/to/empty-scratch /path/to/artifacts
```

Keep the scratch and artifact directories separate and non-nested. The script checks that both builds, using separate source paths and Cargo homes, produce identical Wasm and glue without machine-specific paths. Compare the emitted `SHA256SUMS` with the CI artifact for the same revision.

## Migrating to 2.1.0

- From `bip85_entropy` 1.0.3 or the Cargokit `bip85` 3.0.0 plugin, depend on `bip85_entropy: ^2.1.0` and import `package:bip85_entropy/bip85_entropy.dart`. Use Dart SDK `^3.14.0` and install the pinned Rust toolchain for native builds: `hook/build.dart` builds local Rust source with Cargo `--locked`.
- Replace legacy `LibBip85.init()` with `await Bip85.init()` in **every isolate**, including background isolates. On Web, pass the optional `wasmUri` if using a custom asset directory.
- The `package:bip39_mnemonic` re-export is gone. Use `Bip85Mnemonic` (`words`, `sentence`, `language`, `wordCount`) and the `Bip85Language` and `Bip85WordCount` enums. Japanese `sentence` uses U+3000; compare `words` if the predecessor used a different separator.
- Replace string-returning `deriveFromRawPath` / `deriveFromHardenedPath` with `Bip85.deriveFromPath` or `Bip85.derive` with a typed `Bip85Path`. Both return a sealed `Bip85Output`. Use `Bip85.deriveEntropy` for raw entropy, or a dedicated method such as `Bip85.deriveMnemonic` when the application is known.
- Unlike Dart 1.0.3, `deriveXprv` preserves the source network: a `tprv` now yields a `tprv`. Verify persisted results that depended on the old mainnet encoding.
- Official Nostr uses `m/83696968'/128002'/<identity>'/<index>'` with both indices at least 1. There is no `9000'` alias, and changing the application number changes the key.

```dart
// Before: bip85_entropy 1.0.3.
final sentence = Bip85Entropy.deriveFromRawPath(
  xprvBase58: root,
  path: "39'/0'/12'/0'",
);
```

```dart
// After: bip85_entropy 2.1.0, in an async function.
await Bip85.init();
final output = Bip85.deriveFromPath(xprv: root, path: "39'/0'/12'/0'");
final sentence = switch (output) {
  Bip85MnemonicOutput(:final mnemonic) => mnemonic.sentence,
  _ => throw StateError('Expected BIP-39 output'),
};
```

**Preserve recovery for stored paths.** V2 rejects unhardened children (`m/1608'/0'/7`), rooted paths without the BIP-85 purpose (`m/1608'/0'/7'`), and unrooted paths starting with that purpose. Keep the original records and track which predecessor wrote them. Normalize historical all-hardened forms only after verifying the old and new results byte for byte. Do not harden legacy unhardened children: this changes the derivation. Use the strict v2 format for new records and retain a private, consumer-owned fallback for stored unhardened paths, tested against the predecessor before cutover.

## Release staging

From the repository root, use the canonical `./tools/stage_dart_package.sh /path/to/empty-stage` command. It stages only tracked files from the Dart package, locked Rust source workspace and Web builder. It rejects changes to those paths unless `--allow-dirty` is explicitly used for local testing. Run `dart pub publish --dry-run --ignore-warnings` in the staged directory before `dart pub publish`; the dry run permits warnings about the intentional exact FRB and FRB hooks pins.

## Errors

`Bip85Exception.error` is a sealed `Bip85Error` with 33 subclasses. Match by type (for example, `Bip85ConflictingInitError`) or by its stable `code`. Initialization failures use `Bip85InvalidWasmUriError`, `Bip85InitFailedError` or `Bip85ConflictingInitError`. Bridge panic errors and poisoned-handle errors do not include the original panic text.

## BIP-85 v2.1.1 applications

| Application | Output and parameters after the application number |
| --- | --- |
| `39'` — BIP-39 | Mnemonic in one of 10 languages; 12, 15, 18, 21, or 24 words. Parameters: language, word count, index. |
| `2'` — HD-Seed WIF | Compressed WIF (`deriveWif`), preserving mainnet or testnet. Parameter: index. |
| `32'` — XPRV | Depth-zero `xprv` or `tprv` (`deriveXprv`), preserving the root's network. Parameter: index. |
| `128169'` — HEX | Lowercase hex for 16–64 entropy bytes. Parameters: byte count, index. |
| `707764'` — Base64 | RFC 4648 password, 20–86 characters, without padding. Parameters: length, index. |
| `707785'` — Base85 | RFC 1924 password, 10–80 characters. Parameters: length, index. |
| `89101'` — Dice | Zero-based rolls. Parameters: sides (at least 2), roll count (at least 1), index. Use `deriveDice` up to 65,536 rolls or `openDice` with `readRolls` for chunked reads. |
| `828365'` — RSA / RSA-GPG | Raw entropy and DRNG only; no RSA key generator. Parameters: key bits, index, optional GPG subkey (0 encryption, 1 authentication, 2 signature). |
| `128002'` — Nostr | Scalar-checked NIP-19 Bech32 `nsec` or 32 raw secret bytes. Identity and index must each be at least 1. |
| `Custom` | 64 raw entropy bytes; an unreserved application number followed by 1–253 hardened child indices, which can individually be zero. |

Hardened indices, including dice sides and roll count, are bounded by `2^31 - 1`, not the `2^32 - 1` mentioned in the BIP-85 dice prose. Dice requests above the synchronous limit require chunked reads; synchronous derivation never truncates them. Matching RSA DRNG streams do not guarantee matching keys across different prime-search implementations; the GPG creation timestamp alone does not guarantee matching OpenPGP fingerprints.

## Paths and compatibility

Use `m/83696968'/<app>'/<child>'[/...]`. Compatibility extensions accept `h` and `H` hardening suffixes and application-relative paths such as `39'/0'/12'/0'`; canonical paths always use the full rooted form and `'`. Valid `xprv` or `tprv` starting keys can have BIP-32 `depth > 0`; `m/` is relative to the supplied key, not necessarily a BIP-32 master key. Testnet WIF is a network-preservation extension. Neither a rooted path missing the `83696968'` purpose, an unrooted path starting with that purpose, nor an unhardened child is accepted.

## Secret hygiene

The Rust core wraps its own intermediate 32-byte and 64-byte secret buffers in `Zeroizing`. When `Bip85Drng` drops, `sha3 0.10.9` with `zeroize` clears the 25 Keccak sponge lanes, not the XOF `EagerBuffer` output block in `digest 0.10.7`.

With the `zeroize` feature, `bip39 2.2.2` clears `bip39::Mnemonic`'s word-index array on drop. The Rust `Bip85Mnemonic` likewise zeroes its owned `words` and `sentence` strings on drop.

Local buffer clearing does not provide end-to-end erasure. `Bip85CustomEntropyOutput.entropy` (64 bytes) and `Bip85DiceOutput.rolls` are mutable buffers that callers can wipe. Wiping or mutating them changes the output's equality and hash code, so do not mutate these outputs while in a set or used as map keys. `bitcoin 0.32.103`'s `Xpriv`, `bitcoin_hashes 0.14.101`'s HMAC/SHA-512 state and dependency temporaries, FRB serialization buffers, Dart GC-managed `String` and `Uint8List` values, and JS heap or Wasm linear-memory copies are not guaranteed erased. Do not log root keys or derived secrets, including raw strings or byte arrays.
