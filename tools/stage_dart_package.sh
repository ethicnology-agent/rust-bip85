#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 || -z $1 ]]; then
  echo "Usage: $0 <empty-destination-directory>" >&2
  exit 2
fi

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
package="$root/packages/bip85_entropy"
mkdir -p -- "$1"
destination="$(cd -- "$1" && pwd -P)"
case "$destination/" in
  "$package/"*|"$root/crates/"*)
    echo 'Choose a destination outside the source package and crates.' >&2
    exit 2
    ;;
esac
if [[ -n "$(ls -A -- "$destination")" ]]; then
  echo "Destination is not empty: $destination" >&2
  exit 2
fi

cp "$root/LICENSE" "$package/"{CHANGELOG.md,README.md,analysis_options.yaml,pubspec.yaml} "$destination/"
tar -C "$package" --exclude=target -cf - hook lib test |
  tar -C "$destination" -xf -
mkdir "$destination/rust"
cp "$root/"{Cargo.toml,Cargo.lock,rust-toolchain.toml,README.md} "$destination/rust/"
tar -C "$root" --exclude=target -cf - crates/bip85 crates/bip85-ffi |
  tar -C "$destination/rust" -xf -
