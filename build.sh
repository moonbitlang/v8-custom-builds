#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
root=$PWD
target=$(rustc -vV | sed -n 's/^host: //p' | tr -d '\r')
lib=librusty_v8
ext=a
case "$target" in
  aarch64-apple-darwin) clang_base=${CLANG_BASE_PATH:-$(brew --prefix llvm@20)} ;;
  aarch64-unknown-linux-gnu) clang_base=${CLANG_BASE_PATH:-/usr/lib/llvm-20} ;;
  x86_64-unknown-linux-gnu) clang_base= ;;
  x86_64-pc-windows-msvc)
    clang_base=
    lib=rusty_v8
    ext=lib
    export DEPOT_TOOLS_WIN_TOOLCHAIN=0
    ;;
  *) echo "Unsupported Rust host: $target" >&2; exit 1 ;;
esac
profile="$root/profiles/moonrun"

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
while IFS= read -r entry; do
  case "$entry" in
    rusty_v8/*) upstream=. ;;
    v8/*) upstream=v8 ;;
    *) echo "Unknown patch target: $entry" >&2; exit 1 ;;
  esac
  echo "Applying $entry"
  patch -d "$upstream" -p1 -F 0 < "$root/patches/$entry"
done < "$root/patches/series"
if ! command -v python >/dev/null; then
  ln -s "$(command -v python3)" "$work/bin/python"
fi
export PATH="$work/bin:$work/tools/gn:$work/tools/ninja:$PATH"
python tools/ninja_gn_binaries.py --dir "$work/tools"

mkdir -p out/moonrun
cp "$profile/args.gn" out/moonrun/args.gn
if [[ -n "$clang_base" ]]; then
  version=$("$clang_base/bin/clang" -dumpversion)
  major=${version%%.*}
  if [[ $target == aarch64-unknown-linux-gnu ]]; then
    # Keep the archive's glibc requirements independent of the build host.
    python build/linux/sysroot_scripts/install-sysroot.py --arch=arm64
    printf 'use_sysroot = true\n' >> out/moonrun/args.gn
    # Ubuntu and Chromium give the same compiler-rt archive different paths.
    # Expose the driver's selected archive under GN's name in the scratch tree.
    builtins=$("$clang_base/bin/clang" --rtlib=compiler-rt --print-libgcc-file-name)
    test -f "$builtins"
    runtime="$work/llvm/lib/clang/$major/lib/$target"
    mkdir -p "$runtime"
    ln -s "$builtins" "$runtime/libclang_rt.builtins.a"
    ln -s "$clang_base/bin" "$work/llvm/bin"
    clang_base="$work/llvm"
  fi
  printf 'clang_base_path = "%s"\nclang_version = "%s"\ntreat_warnings_as_errors = false\n' \
    "$clang_base" "$major" >> out/moonrun/args.gn
else
  python tools/clang/scripts/update.py
fi
if [[ $target == aarch64-apple-darwin ]]; then
  printf 'target_cpu = "arm64"\nuse_lld = false\n' >> out/moonrun/args.gn
fi
gn gen out/moonrun
ninja -C out/moonrun -j "${NINJA_JOBS:-3}" rusty_v8

name="${lib}_release_${target}.${ext}.gz"
gzip -nc "out/moonrun/obj/$lib.$ext" > "$work/package/$name"
git -C "$root/rusty_v8" ls-files -z --recurse-submodules -- \
    ':(glob,icase)**/license*' ':(glob,icase)**/copying' \
    ':(glob,icase)**/copying.*' ':(glob,icase)**/notice*' |
  while IFS= read -r -d '' notice; do
    printf '\n===== %s =====\n' "$notice"
    cat "$notice"
  done > "$work/package/NOTICES.txt"
cd "$work/package"
if command -v sha256sum >/dev/null; then
  sha256sum "$name" NOTICES.txt > SHA256SUMS
else
  shasum -a 256 "$name" NOTICES.txt > SHA256SUMS
fi
mkdir -p "$root/dist/$target"
mv "$name" NOTICES.txt SHA256SUMS "$root/dist/$target/"
