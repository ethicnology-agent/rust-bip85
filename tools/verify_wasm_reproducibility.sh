#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 2 ]]; then
  echo "Usage: $0 <scratch-directory> <artifact-directory>" >&2
  exit 2
fi

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
mkdir -p -- "$1" "$2"
scratch="$(cd -- "$1" && pwd -P)"
artifacts="$(cd -- "$2" && pwd -P)"
export CC_wasm32_unknown_unknown="${CC_wasm32_unknown_unknown:-clang-14}"
export AR_wasm32_unknown_unknown="${AR_wasm32_unknown_unknown:-llvm-ar-14}"

build_at() (
  local source="$1" output="$2"
  mkdir -- "$source"
  tar -C "$root" --exclude=target -cf - Cargo.toml Cargo.lock rust-toolchain.toml \
    crates/bip85 crates/bip85-ffi tools/wasm-glue |
    tar -C "$source" -xf -
  cd "$source"

  # Compile both the bridge and the generator from this copy, without reusing
  # build outputs from the other checkout (dependency downloads can be shared).
  export CARGO_TARGET_DIR="$source/target"
  export RUSTFLAGS="--remap-path-prefix=$source=/bip85"
  # Clang's spelling for the same source path remap.
  export CFLAGS_wasm32_unknown_unknown="-ffile-prefix-map=$source=/bip85"
  cargo build --locked --release -p bip85-ffi --target wasm32-unknown-unknown
  cargo run --locked --manifest-path tools/wasm-glue/Cargo.toml -- \
    "$CARGO_TARGET_DIR/wasm32-unknown-unknown/release/bip85_ffi.wasm" "$output"
)

build_at "$scratch/a" "$artifacts"
build_at "$scratch/independent-checkout" "$scratch/comparison"
(
  cd "$artifacts"
  sha256sum bip85_ffi.js bip85_ffi_bg.wasm | tee SHA256SUMS
)
(
  cd "$scratch/comparison"
  sha256sum -c "$artifacts/SHA256SUMS"
)
