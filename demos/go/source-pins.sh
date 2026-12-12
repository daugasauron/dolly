# The go demo's upstream source pins, sourced by config/source-pins.sh.

# The seed: Go's commands for dolly/wasm64 as the previous round built them
# (demos/go/pin-seed.mjs writes both lines).
DOLLY_GO_SEED_URL='https://github.com/daugasauron/dolly/releases/download/v0.1.11/dolly-go-seed-ffc66cedf60518313775bef8b0ddf646ec8aeeaa7fd4e2fff0bf20a6079749e7.tar.gz'
DOLLY_GO_SEED_SHA256=ffc66cedf60518313775bef8b0ddf646ec8aeeaa7fd4e2fff0bf20a6079749e7
# Go: the release's source, patched for GOOS=dolly GOARCH=wasm64 (demos/go), and upstream's
# linux/amd64 toolchain of the same release, which vendors Go programs' modules and
# cross-builds the tools rclone's staging lists files with (build-go-toolchain.sh).
DOLLY_GO_VERSION=1.27.5
DOLLY_GO_URL='https://go.dev/dl/go1.27.5.src.tar.gz'
DOLLY_GO_SHA256=72b8bac669666b1a72706f0703babf8936f316183afd4cdc479adb2a59b34779
DOLLY_GO_HOST_URL='https://go.dev/dl/go1.27.5.linux-amd64.tar.gz'
DOLLY_GO_HOST_SHA256=174b28eaedab04ef98bf14ee72d24122d14f66fcde618c76028b61d9f88fff91
# esbuild, the JavaScript and TypeScript bundler, built by the go package; its one module
# dependency (golang.org/x/sys) is vendored at staging and checked against its go.sum.
DOLLY_ESBUILD_VERSION=0.28.2
DOLLY_ESBUILD_URL='https://github.com/evanw/esbuild/archive/refs/tags/v0.28.2.tar.gz'
DOLLY_ESBUILD_SHA256=300162f899361d9f0263065f8728ef9086dcfc1a3d36bcbc4e0abe5de9c58bf8
