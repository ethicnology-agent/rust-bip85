#!/usr/bin/env bash
set -euo pipefail

allow_dirty=false
if [[ ${1-} == --allow-dirty ]]; then
  allow_dirty=true
  shift
fi
if [[ $# != 1 || -z $1 ]]; then
  echo "Usage: $0 [--allow-dirty] <empty-destination-directory>" >&2
  exit 2
fi

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
package_prefix=packages/bip85_entropy
package="$root/$package_prefix"
# Resolve both symlinks and nonexistent path components before creating anything.
if realpath -m -- . >/dev/null 2>&1; then
  destination="$(realpath -m -- "$1")"
else
  destination="$(python3 -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$1")"
fi
case "$destination/" in
  "$package/"*|"$root/crates/"*)
    echo 'Choose a destination outside the source package and crates.' >&2
    exit 2
    ;;
esac
if [[ -d $destination && -n "$(ls -A -- "$destination")" ]]; then
  echo "Destination is not empty: $destination" >&2
  exit 2
fi

rust_version="$(sed -nE 's/^version[[:space:]]*=[[:space:]]*"([^"]+)".*/\1/p' "$root/crates/bip85/Cargo.toml")"
dart_version="$(sed -nE 's/^version:[[:space:]]*([^[:space:]]+)[[:space:]]*$/\1/p' "$package/pubspec.yaml")"
if [[ -z $rust_version || $rust_version != "$dart_version" ]]; then
  echo "Rust and Dart package versions must match (Rust: $rust_version; Dart: $dart_version)." >&2
  exit 1
fi

paths=(
  LICENSE Cargo.toml Cargo.lock rust-toolchain.toml README.md
  crates/bip85 crates/bip85-ffi
  "$package_prefix/CHANGELOG.md" "$package_prefix/README.md"
  "$package_prefix/analysis_options.yaml" "$package_prefix/pubspec.yaml"
  "$package_prefix/hook" "$package_prefix/lib" "$package_prefix/test"
  tools/verify_wasm_reproducibility.sh
  tools/wasm-glue/Cargo.toml tools/wasm-glue/Cargo.lock tools/wasm-glue/src/main.rs
)
if ! $allow_dirty && ! git -C "$root" diff --quiet HEAD -- "${paths[@]}"; then
  echo 'Commit changes to staged source paths, or pass --allow-dirty for local testing.' >&2
  exit 1
fi

mkdir -p -- "$destination"
git -C "$root" ls-files -z -- "${paths[@]}" |
  while IFS= read -r -d '' path; do
    case "$path" in
      "$package_prefix/"*) relative="${path#"$package_prefix/"}" ;;
      LICENSE) relative=LICENSE ;;
      *) relative="rust/$path" ;;
    esac
    source_dir="$(dirname -- "$root/$path")"
    if [[ ! -f "$root/$path" || -L "$root/$path" ||
          "$(cd -- "$source_dir" && pwd -P)" != "$source_dir" ]]; then
      echo "Expected a regular tracked file: $path" >&2
      exit 1
    fi
    mkdir -p -- "$(dirname -- "$destination/$relative")"
    cp -p -- "$root/$path" "$destination/$relative"
  done
