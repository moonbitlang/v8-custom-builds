# Trimmed V8 for Moonrun

This repository builds a trimmed native archive for Moonrun's default `v8` Cargo feature on Linux (x86_64 and arm64), macOS (arm64) and Windows (x86_64 MSVC). The `rusty_v8` submodule pins the upstream Rust crate's native sources to v137.3.0, including V8 13.7.152.14, the C++ adapter and its build dependencies.

## Use a CI artifact

Download the `rusty-v8-<target>` artifact for your Rust host from a successful **Build and test Moonrun** run. Extract each revision into its own directory so Cargo sees the archive path change. Verify the contents with `sha256sum -c SHA256SUMS` (on macOS, `shasum -a 256 -c SHA256SUMS`).

From a Moon checkout whose `Cargo.lock` selects the matching `v8` version, point Cargo to the extracted `.gz` archive. The following example uses arm64 macOS.

```sh
RUSTY_V8_ARCHIVE="$archive_dir/librusty_v8_release_aarch64-apple-darwin.a.gz" \
  cargo build --release --locked -p moonrun
```

The upstream Rust crate links the selected archive into Moonrun. Moon CI already uses the same variable when selecting the upstream archive. [Moon archive setup](https://github.com/moonbitlang/moon/blob/152033ac3633b5f5e4477ddeee6053a4fe40426b/.github/actions/setup-rusty-v8/action.yml#L35-L76)

## Build from source

Run `./build.sh` from a Git checkout with Rust and Python 3 installed. On macOS, install the Xcode command line tools and LLVM 20 (`brew install llvm@20`). On arm64 Ubuntu, install `clang-20 llvm-20 lld-20 libclang-rt-20-dev`. On x86_64 Linux and Windows, the script fetches the pinned Chromium Clang. Windows also requires Git Bash, Visual Studio 2022 with the C++ workload, and the Windows SDK. Set `NINJA_JOBS` to adjust parallelism. The script writes the compressed archive, license notices and SHA-256 manifest to `dist/<target>/`.

The Linux arm64 build uses Chromium's pinned Debian sysroot to select its glibc headers and libraries. CI links the resulting archive into Moonrun and runs the tests on Ubuntu 22.04 arm64.

The [GN arguments](profiles/moonrun/args.gn) select V8 features and retain the upstream release optimization levels. Each patch targets one upstream checkout. The [patch series](patches/series) lists them in build order.

The rusty_v8 adapter links ICU Common for its locale functions. The V8 profile uses the upstream Wasm compiler. JavaScript source compilation, RegExp compilation and matching, and JavaScript `String.prototype.split` report exceptions. MoonBit string splitting and Regex remain available on Wasm. The profile skips JS TurboFan optimization and uses the general JSON stringifier. The context omits `Temporal` and `Date.prototype.toTemporalInstant`, including when `--harmony-temporal` is set.

The [C++ builtin entry patch](patches/v8/0002-share-cpp-builtin-entries.patch) gives builtin dispatch and snapshot generation the same native address for each ID. Feature patches select C++ entries through `BUILTIN_LIST_DISABLED_CPP`. The [Temporal patch](patches/v8/0004-no-temporal.patch) reuses V8's declaration blocks to select those entries. The final three patches disable JS source parsing and RegExp compilation and matching, which V8 Inspector uses for expression evaluation and pattern matching.

Each native runner builds its archive, links a pinned Moonrun against it, and runs the default Moonrun tests and the upstream async suite before uploading the archive.

## Earlier wee8 releases

Consumers of the former Wasm C API backend can retrieve its wrapper and native artifacts at their pinned Git revision and release. [wee8 release history](https://github.com/moonbitlang/v8-custom-builds/releases) · [Last wee8 producer before migration](https://github.com/moonbitlang/v8-custom-builds/tree/52d75e75700d962e8f0bb3d33adc1fba7eac639b)
