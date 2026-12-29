# 2.1.0

Unifies `bip85_entropy` 1.0.3 (`ethicnology/dart-bip85-entropy`), `bip85_extended` 1.1.0, and the legacy `bindings/dart-bip85` Cargokit plugin. See the [migration guide](https://github.com/ethicnology/rust-bip85/blob/master/MIGRATION.md) for the full mapping and recovery checklist.

| Previously | In 2.1.0 |
| --- | --- |
| Separate Dart package, Rust crate, and Flutter Cargokit plugin with prebuilt binaries. | Dart SDK `^3.14.0` (no Flutter SDK dependency); native `hook/build.dart` requires the pinned Rust toolchain and builds workspace sources with Cargo `--locked`. It downloads no prebuilt binaries. Offline builds require a consumer-configured Cargo cache or vendor source. Keep all `flutter_rust_bridge` components in multi-FRB workspaces at exactly `2.13.0`. |
| Predecessor startup or `LibBip85` initialization. | Await `Bip85.init({Uri? wasmUri, bool allowCrossOriginWasm = false})` in every isolate before synchronous calls, including background isolates and WorkManager entry points. |
| `package:bip39_mnemonic` re-export and legacy word-list helpers. | Use `Bip85Mnemonic.words`, `.sentence`, `.language`, and `.wordCount`. Japanese sentences use `\u3000` (U+3000), unlike `bipsea`'s U+0020. No raw entropy copy is retained; use `Bip85.deriveEntropy`. |
| String-returning `deriveFromRawPath` / `deriveFromHardenedPath`, or legacy Rust raw derivation and separate formatters. | `Bip85.derive` / `Bip85.deriveFromPath` return sealed `Bip85Output`. Raw entropy is available separately. `deriveWif` and `deriveXprv` preserve testnet WIF and `tprv` when given a `tprv` root; unlike Dart 1.0.3, `deriveXprv` no longer emits a mainnet key from a testnet root. |
| Unmerged Nostr draft `9000'`. | Official BIP-85 v2.1.1 `128002'`: `identity >= 1`, `index >= 1`, and zero fails with `ReservedIndex`. Validate `1 <= k < n` and encode using NIP-19 Bech32 `nsec`. There is no alias for the draft. |
| Non-standard persisted paths. | Require canonical rooted or valid application-relative hardened paths. Reject `m/1608'/0'/7`, `m/1608'/0'/N'`, and unrooted `83696968'/...`. Consumers own normalization and any private unhardened recovery fallback outside `bip85`; use differential tests against the predecessor before cutover. |

- Adds the BIP-85 v2.1.1 application set, including streamed dice rolls and DRNG-only RSA/RSA-GPG support. Reserving a newly standardized application number in the future requires a **major semver bump** because the number was previously valid as `Custom`.
- On Web, same-origin Wasm is required by default, with explicit opt-in for trusted cross-origin hosting. Loader failures have typed error codes without browser or FFI diagnostics.
- Web glue and Wasm fetches reject redirects. Strict Content Security Policies must allow `blob:` in `script-src` for verified glue execution.
- The published archive includes the reproducible Wasm builder at `./rust/tools/verify_wasm_reproducibility.sh`.
