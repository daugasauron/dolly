# Canonical upstream source pins for Dolly's reproducible build.
# This file is shell syntax so the fetch/build scripts consume it directly.

DOLLY_EMSDK_VERSION=6.0.8
DOLLY_EMSDK_IMAGE='docker.io/emscripten/emsdk:6.0.8@sha256:8714ed3a9fb585e662c931259a996bac36a57a8dd34b81e8277436fd77364475'
DOLLY_EMSCRIPTEN_COMMIT=aeb67926e7de656da38bc807d83050af93578758
DOLLY_EMSCRIPTEN_URL='https://github.com/emscripten-core/emscripten.git'
DOLLY_EMSCRIPTEN_CHECKOUT=emscripten-source
DOLLY_EMSCRIPTEN_SPARSE='system/lib/libcxx system/lib/libcxxabi system/lib/libunwind system/lib/llvm-libc'

# The seed's compiler and Clang's resource headers, as the llvm-cc image built
# them from DOLLY_LLVM_COMMIT (demos/llvm/pin-seed-compiler.mjs writes both lines).
DOLLY_SEED_COMPILER_URL='https://github.com/daugasauron/dolly/releases/download/v0.1.11/dolly-seed-compiler-5b203da45839cf7112877ab5d8a2176b43327a6c472de46d763543b20fc87d36.tar'
DOLLY_SEED_COMPILER_SHA256=5b203da45839cf7112877ab5d8a2176b43327a6c472de46d763543b20fc87d36
# The compiler's runtimes at its LLVM commit (demos/llvm's DOLLY_LLVM_COMMIT), which
# the seed compiles in Dolly: compiler-rt's builtins (libc/prepare.sh), libc++,
# libc++abi and libunwind (Dollyfile-system-build), and the parts of LLVM's libc
# libc++ includes.
DOLLY_LLVM_RUNTIMES_COMMIT=4bfd08c2d769736841ae4f5705d76fa6daa39027
DOLLY_LLVM_RUNTIMES_URL='https://github.com/llvm/llvm-project.git'
DOLLY_LLVM_RUNTIMES_SPARSE='compiler-rt/lib/builtins libcxx/include libcxx/src libcxx/vendor libcxxabi/include libcxxabi/src libunwind/include libunwind/src libc/shared libc/src/__support libc/hdr libc/include'

DOLLY_SBASE_COMMIT=c546c3a5724c81cee9a11d816a38ccdf17472129
DOLLY_SBASE_URL='https://git.suckless.org/sbase'

DOLLY_AWK_COMMIT=72e9b56caddb4a6f8d1405315a5183c26b8650a4
DOLLY_AWK_URL='https://github.com/onetrueawk/awk.git'

DOLLY_ZIG_VERSION=0.17.0
DOLLY_ZIG_URL='https://ziglang.org/download/0.17.0/zig-0.17.0.tar.xz'
DOLLY_ZIG_SHA256=b6c7f1728f043700d6529bac980800792f824256a9d2f1839b3d62beed0b8abd

DOLLY_WAMR_COMMIT=68b8ed3892b857218cb2d0fb7369431fae6fc801
DOLLY_WAMR_URL='https://github.com/bytecodealliance/wasm-micro-runtime.git'

# libghostty-vt 1.0.0 (tag vt-1.0.0), the terminal's VT library.
DOLLY_GHOSTTY_COMMIT=0fa3d577a5614150ff8e2c152de5fb9d5c6d2dec
DOLLY_GHOSTTY_URL='https://github.com/ghostty-org/ghostty.git'
# Wuffs, which Ghostty's terminal library takes for kitty graphics, and the
# support files of translate-c's output: Ghostty's own pins of them
# (pkg/wuffs/build.zig.zon, pkg/translate-c/build.zig.zon).
DOLLY_WUFFS_URL='https://deps.files.ghostty.org/wuffs-7411f488fe2e2c205c3d3b3d28638b7356522930.tar.gz'
DOLLY_WUFFS_SHA256=17877d346f7988651d6c62e45b2e3b05c86809a6442c5e34612374b2a9719a1c
DOLLY_TRANSLATE_C_URL='https://deps.files.ghostty.org/translate_c-02ff0c523fb92a38939b04d0145c4a9602a74d56.tar.gz'
DOLLY_TRANSLATE_C_SHA256=e344433bcce14759529e58ea600e67d7c39846b1775b122f88db7cb4dad58591

DOLLY_UUCODE_VERSION=0.2.0
DOLLY_UUCODE_COMMIT=1fb73433bba5d93366c57f23ff2e9d7939746500
DOLLY_UUCODE_URL='https://deps.files.ghostty.org/uucode-1fb73433bba5d93366c57f23ff2e9d7939746500.tar.gz'
DOLLY_UUCODE_SHA256=9e574f5b72c07f426eb31e2604860f22ba0fc5f9ccb44ef44e3212a5e9001828

DOLLY_CURL_VERSION=8.24.0
DOLLY_CURL_COMMIT=e84766b621302deca6061aa5687a24e73bfaabbe
DOLLY_CURL_URL='https://github.com/curl/curl.git'

DOLLY_ZLIB_VERSION=1.4
DOLLY_ZLIB_COMMIT=99623ef7097352da7993ba614161fd6a311e046e
DOLLY_ZLIB_URL='https://github.com/madler/zlib.git'

DOLLY_GIT_VERSION=2.56.1
DOLLY_GIT_COMMIT=03b41523c576f26ad34085378717a0c1b287470f
DOLLY_GIT_URL='https://github.com/git/git.git'

DOLLY_MAKE_VERSION=4.4.1
DOLLY_MAKE_URL='https://ftp.gnu.org/gnu/make/make-4.4.1.tar.gz'
DOLLY_MAKE_SHA256=dd16fb1d67bfab79a72f5e8390735c49e3e8e70b4945a15ab1f81ddb78658fb3

# GNU config's config.guess and config.sub, with Dolly named (gnu-config-dolly.patch):
# a recipe copies them over its tarball's before ./configure.
DOLLY_GNU_CONFIG_COMMIT=428664896cf9e92d264976a960c76660938dffce
DOLLY_GNU_CONFIG_URL='https://git.savannah.gnu.org/git/config.git'

# The newest less that GNU termcap serves: from 701 on less asks for a
# capability before tgetent when its output is not a terminal, which termcap
# 1.3.1 does not survive.
DOLLY_LESS_VERSION=692
DOLLY_LESS_URL='https://www.greenwoodsoftware.com/less/less-692.tar.gz'
DOLLY_LESS_SHA256=61300f603798ecf1d7786570789f0ff3f5a1acf075a6fb9f756837d166e37d14

DOLLY_TERMCAP_VERSION=1.3.1
DOLLY_TERMCAP_URL='https://ftp.gnu.org/gnu/termcap/termcap-1.3.1.tar.gz'
DOLLY_TERMCAP_SHA256=91a0e22e5387ca4467b5bcb18edf1c51b930262fd466d5fda396dd9d26719100

# IANA's time zone database: the rules (tzdata) and their compiler, zic (tzcode).
DOLLY_TZDB_VERSION=2026f
DOLLY_TZDB_DATA_URL='https://data.iana.org/time-zones/releases/tzdata2026f.tar.gz'
DOLLY_TZDB_DATA_SHA256=01b4a91cec5167ed48c11e8ab78f2048cead78ce94b0cafcad0ae8c5a3044d3d
DOLLY_TZDB_CODE_URL='https://data.iana.org/time-zones/releases/tzcode2026f.tar.gz'
DOLLY_TZDB_CODE_SHA256=5a18da01393679ef2559214dc687563f7f3d05691f6f58b7fbc0166f3e796cd6

DOLLY_SAMURAI_VERSION=1.3
DOLLY_SAMURAI_COMMIT=4288e71812493cb21b54ef23642a13214f44885f
DOLLY_SAMURAI_URL='https://github.com/michaelforney/samurai.git'

DOLLY_BISON_VERSION=3.8.2
DOLLY_BISON_URL='https://ftp.gnu.org/gnu/bison/bison-3.8.2.tar.xz'
DOLLY_BISON_SHA256=9bba0214ccf7f1079c5d59210045227bcf619519840ebfa80cd3849cff5a5bf2

DOLLY_IOSEVKA_COMMIT=bd31a7f57f305d8f7977ab414263a4a1f44a2f84
DOLLY_IOSEVKA_URL='https://raw.githubusercontent.com/iosevka-webfonts/unhinted-iosevkaterm/bd31a7f57f305d8f7977ab414263a4a1f44a2f84/WOFF2-Unhinted/IosevkaTerm-SemiBold.woff2'
DOLLY_IOSEVKA_SHA256=0a3a9977c90f78933597453471070d43939c4e485ed46e3c164a55dcec793a3b
DOLLY_IOSEVKA_TTF_URL='https://raw.githubusercontent.com/iosevka-webfonts/unhinted-iosevkaterm/bd31a7f57f305d8f7977ab414263a4a1f44a2f84/TTF-Unhinted/IosevkaTerm-SemiBold.ttf'
DOLLY_IOSEVKA_TTF_SHA256=fc7f92dcacd0a97fa60e0534e718a1dc17e6f8682c9ac52de834881180c42294
# Subsets the terminal's font on the host (scripts/prepare-image-sources.sh).
DOLLY_FONTTOOLS_VERSION=4.69.1
DOLLY_FONTTOOLS_URL='https://files.pythonhosted.org/packages/43/ef/3575cacafe63d7d78b639e815bb3637cd0a66c6365efc5aed636a92cdb12/fonttools-4.69.1-py3-none-any.whl'
DOLLY_FONTTOOLS_SHA256=20e9dfac71694d9eeae48bb53c877bdf43b914794d69a769940728a1929cc835

DOLLY_DROID_COMMIT=28c94330a909a10a5ab452538c2c97e247c48a13
DOLLY_DROID_URL='https://raw.githubusercontent.com/aosp-mirror/platform_frameworks_base/28c94330a909a10a5ab452538c2c97e247c48a13/data/fonts/DroidSansFallback.ttf'
DOLLY_DROID_SHA256=56d3edfb377a8bc3c4b77f4476405c770173c0e31221ad7c77d0a8e1f3039a3e
DOLLY_DROID_NOTICE_URL='https://raw.githubusercontent.com/aosp-mirror/platform_frameworks_base/28c94330a909a10a5ab452538c2c97e247c48a13/data/fonts/NOTICE'
DOLLY_DROID_NOTICE_SHA256=38751245389e1e23f73e6f5384b5cbe7fa972cc4410c5adc9c04b082a0b9561a

DOLLY_STB_COMMIT=6b5799bae8a1fe3792691ef4b72ae26434c3e799
DOLLY_STB_TRUETYPE_URL='https://raw.githubusercontent.com/nothings/stb/6b5799bae8a1fe3792691ef4b72ae26434c3e799/stb_truetype.h'
DOLLY_STB_TRUETYPE_SHA256=428cfe93520f2aed5e413a220b0db5bba5b17e2ebe5a64e4a8efa9eeeb67ec5f
DOLLY_STB_IMAGE_URL='https://raw.githubusercontent.com/nothings/stb/6b5799bae8a1fe3792691ef4b72ae26434c3e799/stb_image.h'
DOLLY_STB_IMAGE_SHA256=dfc2aadda6295f67f677587773f25e5bf8c8ad427ed0db7c518525c91e72e020

# mandoc: the package, and the formatter of upstream's manual pages.
DOLLY_MANDOC_VERSION=1.14.6
DOLLY_MANDOC_URL='https://mandoc.bsd.lv/snapshots/mandoc-1.14.6.tar.gz'
DOLLY_MANDOC_SHA256=8bf0d570f01e70a6e124884088870cbed7537f36328d512909eb10cd53179d9c

# Neatvi: the vi package.
DOLLY_NEATVI_VERSION=21
DOLLY_NEATVI_URL='https://github.com/aligrudi/neatvi/archive/refs/tags/21.tar.gz'
DOLLY_NEATVI_SHA256=1b5028d5ef8804871b7af459875a7b8043e96a6496b3943e7cc55fc5b3c0cdf4

# Dolly's libc (libc/): upstream musl's release with libc/musl/ laid over it, and
# Doug Lea's malloc, its allocator (libc/prepare.sh).
DOLLY_MUSL_VERSION=1.2.6
DOLLY_MUSL_URL='https://musl.libc.org/releases/musl-1.2.6.tar.gz'
DOLLY_MUSL_SHA256=d585fd3b613c66151fc3249e8ed44f77020cb5e6c1e635a616d3f9f82460512a
DOLLY_DLMALLOC_VERSION=2.8.6
DOLLY_DLMALLOC_URL='https://gee.cs.oswego.edu/pub/misc/malloc-2.8.6.c'
DOLLY_DLMALLOC_SHA256=103602c3fcbe200d5e257cdd7353d84bcc033d887bea3b245321319bf5401f47
# mimalloc: the allocator of a threaded link (libc/mimalloc/); Ladybird pins its own.
DOLLY_LIBC_MIMALLOC_VERSION=3.4.1
DOLLY_LIBC_MIMALLOC_URL='https://github.com/microsoft/mimalloc/archive/refs/tags/v3.4.1.tar.gz'
DOLLY_LIBC_MIMALLOC_SHA256=37107a52c16baa80c5f74861dddda7b27bb9949e41a6637691867a94c88ca446

# Each demo's own pins: demos/DEMO/source-pins.sh.
for demo_pins in "$(dirname -- "${BASH_SOURCE[0]}")"/../demos/*/source-pins.sh; do
  if [[ -f "${demo_pins}" ]]; then source "${demo_pins}"; fi
done
