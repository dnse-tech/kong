# Kong on linux/s390x (big-endian)

Builds the missing s390x leg of Kong and folds it into upstream `kong/kong` multiarch
(`ghcr.io/dnse-tech/kong:<ver>`). Native build on an s390x host (no cross-compile for the
gateway itself). Verified: 3.9.3 (`spec/01-unit`: 3717 pass / 0 fail).

## In-tree changes for s390x
- `WORKSPACE` + `build/patches/rules_rust-0.42.1-s390x-host-triple.patch`: allow s390x as a
  crate_universe host cpu.
- `build/kong_crate/deps.bzl`: register a native s390x rust toolchain (`rust_linux_s390x`,
  `s390x-unknown-linux-gnu`); name must match crate_universe host-tool label template.
- `build/build_system.bzl`: `github_release` fetches assets directly on s390x (no prebuilt `gh` CLI).
- `build/nfpm/{repositories,rules}.bzl`: nfpm s390x binary + Debian arch mapping.
- `build/openresty/wasmx/rules.bzl` + `BUILD.openresty.bazel`: default target for the
  `wasm_runtime` select on platforms without a wasm runtime.
- `build/openresty/patches/lua-cjson-2.1.0.13_01-s390x-safe-decode-errmem.patch`: on s390x the
  C-API `lua_pcall` can report a runtime error as `LUA_ERRMEM`; make `cjson.safe` return nil+msg
  for any pcall error (msg already on stack) instead of raising.
- `kong/pdk/nginx.lua`: treat s390x as a 64-bit arch for the nginx shared-stats ffi types.
- `build/s390x/luaxxhash.lua`: endianness-correct xxhash32 (upstream luaxxhash 1.0.0 reads 4-byte
  words native-endian; xxHash requires little-endian) -> fixes consistent-hashing on big-endian.
  It is a luarocks dep, so it is overlaid onto the image in `kong-s390x-mirror.Dockerfile`.

## Host prerequisites (not in-tree)
- OpenJDK 21 (bazel server); run bazel with `--host_jvm_args=-XX:TieredStopAtLevel=1` to dodge an
  OpenJDK21 C2 SIGSEGV on s390x.
- No official s390x bazel: bootstrap 7.3.1 from `bazel-7.3.1-dist.zip` (`compile.sh`,
  `EXTRA_BAZEL_ARGS=--tool_java_runtime_version=local_jdk --java_runtime_version=local_jdk`).
- rustup stable; crate_universe generator has no s390x prebuilt: build `cargo-bazel` from
  `rules_rust/crate_universe` (first `cargo update -p time --precise 0.3.36`, else E0282 on
  rustc>=1.80), pass via `--repo_env=CARGO_BAZEL_GENERATOR_URL=file://<path>`.

## Build
    export JAVA_HOME=/usr/lib/jvm/java-21-openjdk-s390x PATH=\$HOME/.cargo/bin:\$JAVA_HOME/bin:\$PATH
    bazel --host_jvm_args=-XX:TieredStopAtLevel=1 build --config release --//:wasmx=false \
      --repo_env=CARGO_BAZEL_GENERATOR_URL=file:///path/to/cargo-bazel //build:kong :kong_deb
`--//:wasmx=false` is required: no wasm runtime (v8/wasmer/wasmtime) supports s390x, so proxy-wasm
is omitted on this arch (core gateway unaffected).

## Image + multiarch
    docker buildx build --platform linux/s390x --build-arg KONG_BASE_IMAGE=ubuntu:noble \
      --build-arg KONG_VERSION=<ver> --build-arg KONG_ARTIFACT_PATH=<dir> \
      --build-arg KONG_ARTIFACT=kong.s390x.deb -f build/s390x/kong-s390x-mirror.Dockerfile \
      -t ghcr.io/dnse-tech/kong:<ver>-s390x --push .
    docker buildx imagetools create -t ghcr.io/dnse-tech/kong:<ver> \
      kong/kong:<ver> ghcr.io/dnse-tech/kong:<ver>-s390x
amd64/arm64 children stay byte-identical to upstream (verify by digest).
