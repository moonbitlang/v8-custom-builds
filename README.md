# Trimmed V8 for Moonrun

This repository builds a smaller native archive for Moonrun's default `v8` Cargo feature. The first target is arm64 macOS. The `rusty_v8` submodule pins the upstream Rust crate's native sources to v137.3.0, including V8 13.7.152.14, the C++ adapter and its build dependencies.

## Use a CI artifact

Download the `rusty-v8-aarch64-apple-darwin` artifact from a successful **Build and test Moonrun** run. Extract each revision into its own directory so Cargo sees the archive path change. Verify the contents with `shasum -a 256 -c SHA256SUMS` in that directory.

From a Moon checkout whose `Cargo.lock` selects the matching `v8` version, build with the absolute path to the archive.

```sh
RUSTY_V8_ARCHIVE="$archive_dir/librusty_v8_release_aarch64-apple-darwin.a.gz" \
  cargo build --release --locked -p moonrun
```

The upstream Rust crate links the selected archive into Moonrun. Moon CI already uses the same variable when selecting the upstream archive. [Moon archive setup](https://github.com/moonbitlang/moon/blob/152033ac3633b5f5e4477ddeee6053a4fe40426b/.github/actions/setup-rusty-v8/action.yml#L35-L76)

## Build from source

On arm64 macOS, install the Xcode command line tools, Python 3 and LLVM 20 (`brew install llvm@20`). Run `./build.sh` from a Git checkout. Set `CLANG_BASE_PATH` for a different LLVM 20 installation or `NINJA_JOBS` to adjust parallelism. The script checks out the pinned sources, fetches their GN and Ninja, and writes the compressed archive, license notices and SHA-256 manifest to `dist/aarch64-apple-darwin/`.

The [GN arguments](profiles/moonrun/args.gn) and [compiler wrapper](profiles/moonrun/size-cc.sh) control which features get built and which sources use size optimization. The [source patch](profiles/moonrun/rusty-v8.patch) declares ICU Common for the upstream adapter's locale functions with V8 Intl disabled, and skips the JS TurboFan compilation entry. Wasm uses V8's normal compilation path and startup snapshot.

CI builds a pinned Moonrun with both the official and candidate archives using the same release profile. The workflow summary reports both executable sizes in bytes. A smaller candidate must also run a compiled MoonBit program and pass the default Moonrun tests and the upstream async suite before CI uploads it.

## Earlier wee8 releases

Consumers of the former Wasm C API backend can retrieve its wrapper and native artifacts at their pinned Git revision and release. [wee8 release history](https://github.com/moonbitlang/v8-custom-builds/releases) · [Last wee8 producer before migration](https://github.com/moonbitlang/v8-custom-builds/tree/52d75e75700d962e8f0bb3d33adc1fba7eac639b)
