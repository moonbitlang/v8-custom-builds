# Moonrun with the upstream rusty_v8 bindings

This profile builds the native archive consumed by Moonrun's default `v8` Cargo feature. It targets the C++ sources shipped in the `v8` crate 137.3.0 (V8 13.7.152.14). The crate supplies its original Rust bindings, C++ adapter and embedded startup snapshot. The archive uses the crate's default pointer layout and bundled C++ standard library.

The patch prevents JS functions from entering the TurboFan optimization tier. Wasm uses its normal optimizing entry. Disabling V8 Intl removes an indirect dependency that the upstream adapter needs for its ICU locale functions, so the patch declares ICU common directly on the adapter target.

## Where Moonrun picks up the archive

Moonrun's default `v8` feature selects the Rust crate pinned in Moon's `Cargo.lock`. At build time that crate reads `RUSTY_V8_ARCHIVE` and links the selected archive into the `moonrun` executable. To try a build from this profile, run the following command in the Moon workspace with `CANDIDATE_ARCHIVE` pointing to the matching compressed archive.

```sh
RUSTY_V8_ARCHIVE="$CANDIDATE_ARCHIVE" cargo build --release --locked -p moonrun
```

Moon CI already downloads the official archive from `denoland/rusty_v8` and sets this variable before Cargo runs. The proposed first consumer is an opt-in macOS arm64 job in Moon's conformance workflow. Once a versioned candidate is available, that job can select it through the same setup action. Include the producer revision in both its download cache key and its archive pathname so Cargo can distinguish successive builds of the same V8 version. Switching release builds can be reviewed separately after conformance and performance checks on the supported targets. [Moon archive setup](https://github.com/moonbitlang/moon/blob/152033ac3633b5f5e4477ddeee6053a4fe40426b/.github/actions/setup-rusty-v8/action.yml#L35-L76) · [Moonrun conformance workflow](https://github.com/moonbitlang/moon/blob/152033ac3633b5f5e4477ddeee6053a4fe40426b/.github/workflows/moonrun-conformance.yml#L69-L104)

## Build the archive

Start in the producer repository. Set `V8_CRATE` to the absolute path of the [source package on crates.io](https://static.crates.io/crates/v8/v8-137.3.0.crate). The recipe targets arm64 macOS and assumes a fresh build directory, Python 3 available as `python`, GN, Ninja, Chromium Clang and the target SDK. The package includes `tools/ninja_gn_binaries.py` and `tools/clang/scripts/update.py` to retrieve its pinned tools.

To use an external Clang, set `EXTRA_GN_ARGS` before running the recipe. For example, with LLVM 20 and the system linker, use `clang_base_path = "/path/to/llvm" clang_version = "20" use_lld = false treat_warnings_as_errors = false`.

```sh
set -eu
profile="$PWD/profiles/moonrun"
mkdir -p build/moonrun-137
cd build/moonrun-137
printf '%s  %s\n' 33995a1fee055ff743281cde33a41f0d618ee0bdbe8bdf6859e11864499c2595 "$V8_CRATE" | shasum -a 256 -c -
tar -xzf "$V8_CRATE"
cd v8-137.3.0
patch -p1 < "$profile/rusty-v8.patch"
mkdir -p out/moonrun
cp "$profile/args.gn" out/moonrun/args.gn
printf 'target_cpu = "arm64"\n%s\n' "${EXTRA_GN_ARGS:-}" >> out/moonrun/args.gn
printf 'cc_wrapper = "%s/size-cc.sh"\n' "$profile" >> out/moonrun/args.gn
gn gen out/moonrun
ninja -C out/moonrun rusty_v8
gzip -nc out/moonrun/obj/librusty_v8.a > out/moonrun/librusty_v8.a.gz
```

The compiler wrapper uses `-O3` for the V8 API, execution, handles and API builtin sources and `-Oz` for other compilation units. Moonrun's release profile controls the final executable link.

## Check a Moonrun consumer

Use the same Moon checkout, locked Cargo dependencies, Rust toolchain and final linker for both builds. From the Moon workspace, set `CANDIDATE_ARCHIVE` to the absolute path of the compressed archive. Use a distinct Cargo target directory or archive pathname when comparing successive archives. Cargo cannot detect a change to the contents of a file named by an unchanged environment variable.

```sh
set -eu
for archive in upstream "$CANDIDATE_ARCHIVE"; do
  if [ "$archive" = upstream ]; then
    unset RUSTY_V8_ARCHIVE
  else
    export RUSTY_V8_ARCHIVE="$archive"
  fi
  cargo build --release --locked -p moonrun
  wc -c < "${CARGO_TARGET_DIR:-target}/release/moonrun"
  cargo test --locked -p moonrun
  cargo test --locked -p moonrun --test test test_moonrun_against_upstream_async -- --ignored --exact
done
```

The last test uses the Moon checkout's pinned async submodule and the MoonBit compiler installation from Moonrun's conformance workflow. The producer's existing wee8 release and its Rust crate continue to use their own build recipe.
