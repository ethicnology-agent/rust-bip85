# BIP-85 deterministic entropy

Derive secrets for independent applications from a BIP-32 extended private key, following [BIP-85 v2.1.1](https://github.com/bitcoin/bips/blob/79c931ea/bip-0085.mediawiki). The v2 workspace unifies the Rust crate [`bip85_extended`](https://crates.io/crates/bip85_extended) and [`bip85_entropy`](https://github.com/ethicnology/rust-bip85/tree/master/packages/bip85_entropy), a Dart package without a Flutter SDK dependency. Upgrading? See the [migration guide](#migration-guide-1x---210).

## Architecture and platforms

- [`crates/bip85`](https://github.com/ethicnology/rust-bip85/tree/master/crates/bip85) is the bridge-free Rust core. It handles path validation, entropy derivation, the SHAKE256 DRNG, and application formatting. The core forbids unsafe Rust in its own code but links C `libsecp256k1` through `rust-bitcoin`.
- [`crates/bip85-ffi`](https://github.com/ethicnology/rust-bip85/tree/master/crates/bip85-ffi) adapts the core to `flutter_rust_bridge` with fixed-width wire values and opaque reader handles.
- [`packages/bip85_entropy`](https://github.com/ethicnology/rust-bip85/tree/master/packages/bip85_entropy) exposes a synchronous Dart API after initialization, without a Flutter SDK dependency. Android, iOS, Linux, macOS, and Windows use Dart Native Build Hooks. Web (`dart2js` and `dart2wasm`) uses the same Rust implementation compiled to single-threaded Wasm, without a JavaScript crypto fallback or a `SharedArrayBuffer` requirement.

## BIP-85 v2.1.1 applications

| Application | Output and parameters after the application number |
| --- | --- |
| `39'` — BIP-39 | Mnemonic in one of 10 languages; 12, 15, 18, 21, or 24 words. Parameters: language, word count, index. |
| `2'` — HD-Seed WIF | Compressed WIF, preserving the root's network. Parameter: index. |
| `32'` — XPRV | New depth-zero extended private key, preserving `xprv` or `tprv`. Parameter: index. |
| `128169'` — HEX | Lowercase hex for 16–64 entropy bytes. Parameters: byte count, index. |
| `707764'` — Base64 | RFC 4648 password, 20–86 characters, without padding. Parameters: length, index. |
| `707785'` — Base85 | RFC 1924 password, 10–80 characters. Parameters: length, index. |
| `89101'` — Dice | Zero-based rolls. Parameters: sides (at least 2), roll count (at least 1), index. Use `deriveDice` for up to 65,536 rolls or `openDice` to read in chunks. |
| `828365'` — RSA / RSA-GPG | Raw entropy and DRNG only; no RSA key generator. Parameters: key bits, index, optional GPG subkey (0 encryption, 1 authentication, 2 signature). |
| `128002'` — Nostr | Scalar-checked NIP-19 Bech32 `nsec` or 32-byte secret. Both identity and index must be at least 1. |
| `Custom` | 64 raw entropy bytes for an unreserved application number with 1–253 hardened child indices; individual indices may be zero. |

All path components are limited to `2^31 - 1` by BIP-32 hardened encoding, including dice sides and roll counts, even where BIP-85 prose mentions `2^32 - 1`. Every valid path also supports raw 64-byte entropy and the DRNG. The same DRNG stream does not guarantee identical RSA keys across different prime-search implementations; the GPG creation timestamp alone does not guarantee matching OpenPGP fingerprints.

## Paths and compatibility

The canonical form is `m/83696968'/<app>'/<index>'[/...]`. Compatibility extensions accept `h` or `H` hardening suffixes (normalized to `'`), application-relative paths such as `39'/0'/12'/0'`, and starting keys with BIP-32 `depth > 0`. The `m/` prefix is relative to the supplied key. Testnet WIF is a network-preservation extension: a `tprv` produces testnet WIF and a `tprv` from the XPRV application.

Rooted paths missing `83696968'`, paths starting with an unrooted `83696968'`, and unhardened components are rejected. Official application numbers never fall back to `Custom` when their parameters are invalid. Adding a newly standardized application number requires a major version bump because it reclassifies an existing `Custom` number.

## Rust quick start

Add `bip85_extended = "2.1.0"` to `[dependencies]` in `Cargo.toml`. Native Dart bindings are not needed for Rust consumers.

```rust
use bip85_extended::{Bip85Error, Bip85Path, derive_entropy, parse_root};

fn use_entropy(encoded_root: &str) -> Result<(), Bip85Error> {
    let root = parse_root(encoded_root)?;
    let path = Bip85Path::parse("m/83696968'/0'/0'")?;
    let entropy = derive_entropy(&root, &path)?;
    // Use the bytes here without logging them.
    assert_eq!(entropy.len(), 64);
    Ok(())
}
```

## Dart quick start

Add `bip85_entropy: ^2.1.0` to your dependencies with Dart SDK `^3.14.0` or compatible. Native builds require the pinned Rust toolchain: the build hook compiles local source with Cargo `--locked` and never downloads prebuilt native binaries. Offline builds require a consumer-supplied Cargo cache or vendor configuration.

```dart
import 'package:bip85_entropy/bip85_entropy.dart';

Future<void> startNative() => Bip85.init();

Future<void> startWeb() => Bip85.init(
  wasmUri: Uri.parse('/assets/bip85/bip85_ffi_bg.wasm'),
);
```

Await initialization once in each isolate, including background isolates, before calling synchronous methods. On Web, host matching `bip85_ffi_bg.wasm` and `bip85_ffi.js` under the same directory; see the [Dart package README](https://github.com/ethicnology/rust-bip85/blob/master/packages/bip85_entropy/README.md#web-setup) for build and hosting details.

Run [`./tools/verify_wasm_reproducibility.sh`](https://github.com/ethicnology/rust-bip85/blob/master/tools/verify_wasm_reproducibility.sh) to build path-remapped Wasm and JavaScript glue from two independent source paths and Cargo homes and compare the resulting `SHA256SUMS` with CI for the same revision. Use [`./tools/stage_dart_package.sh`](https://github.com/ethicnology/rust-bip85/blob/master/tools/stage_dart_package.sh) to stage a publishable Dart source archive in an empty directory.

## Migration guide (1.x -> 2.1.0)

### Rust: `bip85_extended` 1.1.0 to 2.1.0

- Keep the `bip85_extended` dependency name, bump its version to `"2.1.0"`, and remove the old `mnemonic` and language feature flags. All 10 BIP-39 languages are always enabled. The word-count enum now includes 15 and 21 in addition to 12, 18 and 24.
- The crate re-exports `bitcoin` and `zeroize` (`pub use bitcoin; pub use zeroize;`), but no longer re-exports `bip39`. Add your own `bip39` dependency if you need to name `bip39::Mnemonic` directly.
- Stop passing `&Secp256k1` to derivation functions. Replace raw `bitcoin::bip32::DerivationPath` with `Bip85Path::parse` for strings or a typed constructor such as `Bip85Path::bip39`, `Bip85Path::xprv` or `Bip85Path::custom`. The old `derive` returned raw entropy; call `derive_entropy` for that, or the new `derive` for a typed `Bip85Output`.
- Borrow from `Zeroizing` outputs rather than copying them unnecessarily. For example, `derive_entropy` returns `Zeroizing<[u8; 64]>`, and `derive_wif` and `derive_xprv_string` return `Zeroizing<String>`. `Bip85Output::Dice(Zeroizing<Vec<u32>>)` holds the dice rolls. `derive_xprv` returns an `Xpriv`; see [secret hygiene](#secret-hygiene) for the limits of clearing.
- Replace `drng::DRNG::new([u8; 64])` with `open_drng(&root, &path)` or, if you already have the entropy, `Bip85Drng::new(&seed)`, which takes `&Zeroizing<[u8; 64]>`. Successive reads continue the same stream.
- As in Rust 1.1.0, `derive_xprv` preserves the starting key's network (`xprv` or `tprv`), and `derive_wif` uses the corresponding mainnet or testnet WIF prefix.
- New in BIP-85 v2.1.1 support: Dice (`89101'`, via `derive_dice` or `open_dice`), RSA and RSA-GPG paths (`828365'`, via `open_drng` or `derive_entropy`, not an RSA key generator), and official Nostr (`128002'`, with `identity >= 1` and `index >= 1`). A key derived under another Nostr application number cannot be recovered by swapping in `128002'`.

Before (1.1.0, with an existing `Xpriv` called `root`):

```rust
use bitcoin::{bip32::DerivationPath, key::Secp256k1};

let path: DerivationPath = "m/0'/0'".parse()?;
let seed = bip85_extended::derive(&Secp256k1::new(), &root, &path)?;
```

After (2.1.0):

```rust
use bip85_extended::{Bip85Drng, Bip85Path, derive_entropy};

let path = Bip85Path::parse("m/83696968'/0'/0'")?;
let seed = derive_entropy(&root, &path)?;
let mut reader = Bip85Drng::new(&seed);
```

### Dart and Flutter: `bip85_entropy` 1.0.3 or Cargokit `bip85` 3.0.0 to `bip85_entropy` 2.1.0

- Use `bip85_entropy: ^2.1.0` and import `package:bip85_entropy/bip85_entropy.dart`. Use Dart SDK `^3.14.0` and install the pinned Rust toolchain for native builds: `hook/build.dart` compiles local Rust source with Cargo `--locked`. Remove the legacy Cargokit plugin dependency and its `LibBip85` initialization.
- Before any synchronous calls, `await Bip85.init()` in **each isolate**, including background isolates and WorkManager entry points. On Web, pass `wasmUri` if you host the matching Wasm and JavaScript glue at a non-default location.
- The `package:bip39_mnemonic` re-export is gone. Use `Bip85Mnemonic` with `Bip85Language` and `Bip85WordCount`. `words` and `sentence` are available; Japanese `sentence` uses U+3000, so compare `words` if migrating from a caller that joined them with ordinary spaces.
- Replace `deriveFromRawPath` and `deriveFromHardenedPath` (which returned `String`) with `Bip85.deriveFromPath` or use `Bip85.derive` with a `Bip85Path`. Both return a sealed `Bip85Output`: match the variant and extract the value you need. Use `Bip85.deriveEntropy` for the raw 64-byte entropy instead of a formatted result.
- Unlike Dart 1.0.3, `Bip85.deriveXprv` preserves the starting key's network. A `tprv` now yields a `tprv` instead of a mainnet `xprv`; verify any persisted output that depended on the previous encoding.
- Official Nostr paths are `m/83696968'/128002'/<identity>'/<index>'`; identity and index both start at 1. There is no alias for the unmerged `9000'` draft. `Bip85.deriveNostr` gives a NIP-19 Bech32 `nsec`.

Before (`bip85_entropy` 1.0.3):

```dart
import 'package:bip85_entropy/bip85_entropy.dart';

String deriveSentence(String root) => Bip85Entropy.deriveFromRawPath(
  xprvBase58: root,
  path: "39'/0'/12'/0'",
);
```

After (`bip85_entropy` 2.1.0):

```dart
import 'package:bip85_entropy/bip85_entropy.dart';

Future<String> deriveSentence(String root) async {
  await Bip85.init(); // Initialize this isolate before calling derivation APIs.
  final output = Bip85.deriveFromPath(xprv: root, path: "39'/0'/12'/0'");
  return switch (output) {
    Bip85MnemonicOutput(:final mnemonic) => mnemonic.sentence,
    _ => throw StateError('Expected BIP-39 output'),
  };
}
```

### Keep historical recovery working

Inventory the paths you stored and which predecessor generated them before upgrading. V2 rejects unhardened children (e.g. `m/1608'/0'/7`), rooted paths missing the BIP-85 purpose (e.g. `m/1608'/0'/7'`), and unrooted paths that start with the purpose. Preserve the original records. Normalize historical all-hardened forms only when you know how the predecessor interpreted them and have verified old and new results byte for byte. Never add apostrophes to an unhardened historical path or rewrite all paths at once: either can change the derived secret.

Use the strict v2 path format for new records. For previously stored unhardened paths, retain a private, consumer-owned recovery fallback outside this package, compare it against the predecessor on fixtures, and verify recovery before removing the old dependency.

## Secret hygiene

The Rust core uses `Zeroizing` for its own intermediate 32-byte and 64-byte secret buffers, including child and Nostr secrets, HMAC output, and the DRNG seed buffer. On `Bip85Drng` drop, `sha3 0.10.9` with `zeroize` clears the 25 Keccak sponge lanes. The separate XOF `EagerBuffer` output block in `digest 0.10.7` is not cleared by that drop.

With the `zeroize` feature, `bip39 2.2.2` clears `bip39::Mnemonic`'s word-index array on drop. The Rust `Bip85Mnemonic` likewise zeroes its owned `words` and `sentence` strings on drop.

This is best-effort local clearing, not end-to-end erasure. There is no erasure guarantee for `bitcoin 0.32.103`'s `Xpriv`, `bitcoin_hashes 0.14.101`'s HMAC/SHA-512 state or dependency temporaries, FRB serialization buffers, Dart GC-managed `String` or `Uint8List` values, or copies on the JS heap or in Wasm linear memory. Do not log root keys, paths paired with secret material, or raw outputs; an ordinary string, byte buffer, or `Zeroizing` wrapper is not a redaction layer.

Sponsored by [Bull Bitcoin](https://bullbitcoin.com).
