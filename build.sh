#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
root=$PWD
target=aarch64-apple-darwin
if [[ $(uname -s) != Darwin || $(uname -m) != arm64 ]]; then
  echo "This Moonrun profile currently targets arm64 macOS." >&2
  exit 1
fi
profile="$root/profiles/moonrun"
clang_base=${CLANG_BASE_PATH:-$(brew --prefix llvm@20)}
test -x "$clang_base/bin/clang++"

git submodule update --init --checkout --depth=1 rusty_v8
git -C rusty_v8 submodule update --init --checkout --depth=1 --jobs 4
mkdir -p build dist
work=$(mktemp -d "$root/build/moonrun.XXXXXXXX")
trap 'rm -rf "$work"' EXIT

# Patch a separate copy. The pinned checkouts stay reusable across builds.
mkdir "$work/src" "$work/bin" "$work/package"
(cd rusty_v8 && git ls-files --recurse-submodules -z | tar -cf - --null -T -) |
  tar -xf - -C "$work/src"
cd "$work/src"
patch -p1 < "$profile/rusty-v8.patch"
python3 tools/ninja_gn_binaries.py --dir "$work/tools"
ln -s "$(command -v python3)" "$work/bin/python"
export PATH="$work/bin:$work/tools/gn:$work/tools/ninja:$PATH"

mkdir -p out/moonrun
cp "$profile/args.gn" out/moonrun/args.gn
cat >> out/moonrun/args.gn <<GN
target_cpu = "arm64"
clang_base_path = "$clang_base"
clang_version = "20"
use_lld = false
treat_warnings_as_errors = false
cc_wrapper = "$profile/size-cc.sh"
GN
gn gen out/moonrun
ninja -C out/moonrun -j "${NINJA_JOBS:-3}" rusty_v8

name="librusty_v8_release_${target}.a.gz"
gzip -nc out/moonrun/obj/librusty_v8.a > "$work/package/$name"
git -C "$root/rusty_v8" ls-files -z --recurse-submodules -- \
    ':(glob,icase)**/license*' ':(glob,icase)**/copying' \
    ':(glob,icase)**/copying.*' ':(glob,icase)**/notice*' |
  while IFS= read -r -d '' notice; do
    printf '\n===== %s =====\n' "$notice"
    cat "$notice"
  done > "$work/package/NOTICES.txt"
cd "$work/package"
shasum -a 256 "$name" NOTICES.txt > SHA256SUMS
mkdir -p "$root/dist/$target"
mv "$name" NOTICES.txt SHA256SUMS "$root/dist/$target/"
