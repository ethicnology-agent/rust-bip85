#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 2 || -z $1 || -z $2 ]]; then
  echo "Usage: $0 <scratch-directory> <artifact-directory>" >&2
  exit 2
fi

canonical_path() {
  python3 -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$1"
}

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(canonical_path "$1")"
artifacts="$(canonical_path "$2")"
if [[ $scratch == "$artifacts" || $scratch/ == "${artifacts%/}/"* ||
      $artifacts/ == "${scratch%/}/"* ]]; then
  echo 'Scratch and artifact directories must be distinct and not nested.' >&2
  exit 2
fi

mkdir -p -- "$scratch" "$artifacts"
cargo_home="$(canonical_path "${CARGO_HOME:-$HOME/.cargo}")"
rustup_home="$(canonical_path "${RUSTUP_HOME:-$HOME/.rustup}")"
cargo_home_b="$scratch/cargo-home-b"
if [[ $cargo_home == "$cargo_home_b" ]]; then
  echo 'Choose scratch outside the second build Cargo home.' >&2
  exit 2
fi
export CC_wasm32_unknown_unknown="${CC_wasm32_unknown_unknown:-clang-14}"
export AR_wasm32_unknown_unknown="${AR_wasm32_unknown_unknown:-llvm-ar-14}"
export RUSTUP_HOME="$rustup_home"

sha256_gen() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$@"
  else
    shasum -a 256 "$@"
  fi
}

sha256_verify() {
  sha256_gen -c "$@"
}

build_at() (
  local source="$1" output="$2" cargo_home="$3"
  mkdir -- "$source"
  tar -C "$root" --exclude=target -cf - Cargo.toml Cargo.lock rust-toolchain.toml \
    crates/bip85 crates/bip85-ffi tools/wasm-glue |
    tar -C "$source" -xf -
  cd "$source"

  # Compile the bridge and generator independently, sharing only downloads.
  export CARGO_HOME="$cargo_home"
  export CARGO_TARGET_DIR="$source/target"
  export RUSTFLAGS="--remap-path-prefix=$source=/bip85 --remap-path-prefix=$cargo_home=/cargo --remap-path-prefix=$rustup_home=/rustup"
  # Use Cargo's encoded form too, so directories with spaces stay single flags.
  printf -v CARGO_ENCODED_RUSTFLAGS '%s\x1f%s\x1f%s' \
    "--remap-path-prefix=$source=/bip85" \
    "--remap-path-prefix=$cargo_home=/cargo" \
    "--remap-path-prefix=$rustup_home=/rustup"
  export CARGO_ENCODED_RUSTFLAGS
  export CC_SHELL_ESCAPED_FLAGS=1
  printf -v CFLAGS_wasm32_unknown_unknown '%q %q %q' \
    "-ffile-prefix-map=$source=/bip85" \
    "-ffile-prefix-map=$cargo_home=/cargo" \
    "-ffile-prefix-map=$rustup_home=/rustup"
  export CFLAGS_wasm32_unknown_unknown
  cargo build --locked --release -p bip85-ffi --target wasm32-unknown-unknown
  cargo run --locked --manifest-path tools/wasm-glue/Cargo.toml -- \
    "$CARGO_TARGET_DIR/wasm32-unknown-unknown/release/bip85_ffi.wasm" "$output"
)

build_at "$scratch/a" "$artifacts" "$cargo_home"
mkdir -- "$cargo_home_b"
for entry in registry config.toml config; do
  if [[ -e "$cargo_home/$entry" ]]; then
    ln -s -- "$cargo_home/$entry" "$cargo_home_b/$entry"
  fi
done
CARGO_NET_OFFLINE=true build_at "$scratch/independent-checkout" "$scratch/comparison" "$cargo_home_b"
(
  cd "$artifacts"
  sha256_gen bip85_ffi.js bip85_ffi_bg.wasm | tee SHA256SUMS
)
(
  cd "$scratch/comparison"
  sha256_verify "$artifacts/SHA256SUMS"
)
python3 - "$artifacts" "$scratch/comparison" "$HOME" "$scratch" "$root" <<'PY'
import os
import sys
from pathlib import Path

for directory in sys.argv[1:3]:
    for filename in ('bip85_ffi_bg.wasm', 'bip85_ffi.js'):
        contents = (Path(directory) / filename).read_bytes()
        for label, path in zip(('HOME', 'scratch', 'root'), sys.argv[3:]):
            if os.fsencode(path) in contents:
                raise SystemExit(f'{filename} contains the machine-specific {label} path')
PY
