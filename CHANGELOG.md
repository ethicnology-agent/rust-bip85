# Changelog

## 2.1.0

### Breaking changes

- `bip85_extended` no longer takes a `&Secp256k1` or an unvalidated `DerivationPath`. Use `Bip85Path`, `derive_entropy` for `Zeroizing` raw bytes, or `derive` for typed output. `Bip85Drng` replaces `drng::DRNG`.
- All 10 BIP-39 languages are always enabled; remove legacy mnemonic and language feature flags. Rust WIF and XPRV outputs continue to preserve the source network. The crate re-exports `bitcoin` and `zeroize`, not `bip39`.
- `bip85_entropy` replaces the old Dart API and Cargokit plugin. Await `Bip85.init()` per isolate, match `Bip85Output` for path-based derivation, and use `Bip85Mnemonic` in place of the `bip39_mnemonic` re-export. Native builds use Dart build hooks and the pinned Rust toolchain.
- Dart `deriveXprv` now preserves the root network rather than returning a mainnet encoding for a testnet root.
- New paths must be hardened and use a supported path form. Before upgrading, see the [migration guide](README.md#migration-guide-1x---210) for historical records and recovery.

### BIP-85 v2.1.1 support

- Added 15- and 21-word BIP-39 outputs, Dice (`89101'`), RSA and RSA-GPG entropy and DRNG paths (`828365'`), and official Nostr (`128002'`, identity and index both starting at 1).
- Pinned the legacy 25-byte DRNG continuation after the official 80-byte vector in both Rust and Dart.

### Packaging and Web

- Web Wasm initialization requires the page's origin by default. Trusted cross-origin hosting requires explicit opt-in; initialization failures now expose typed, redacted codes.
- Web glue and Wasm fetches reject redirects. Strict Content Security Policies must allow `blob:` in `script-src` for verified glue execution.
- The Dart archive includes only tracked files, including the reproducible Web Wasm builder. The builder verifies identical output across source paths and Cargo homes and checks for leaked absolute paths.
