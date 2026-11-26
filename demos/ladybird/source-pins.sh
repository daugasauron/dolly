# The ladybird demo's upstream source pins, sourced by config/source-pins.sh.
# Ladybird has no releases: a commit of its main branch. Its dependencies at the versions its
# vcpkg.json pins (overrides), those Dolly has no package of.
DOLLY_LADYBIRD_COMMIT=48f845b3b4c23b272a650c7886da10f376aa0535
DOLLY_LADYBIRD_URL='https://github.com/LadybirdBrowser/ladybird/archive/48f845b3b4c23b272a650c7886da10f376aa0535.tar.gz'
DOLLY_LADYBIRD_SHA256=68f4ca761c941386234a762e709bc4f7bb28916e7857a2daf31537d946457a1f
DOLLY_LADYBIRD_ICU_VERSION=78.2
DOLLY_LADYBIRD_ICU_URL='https://github.com/unicode-org/icu/releases/download/release-78.2/icu4c-78.2-sources.tgz'
DOLLY_LADYBIRD_ICU_SHA256=3e99687b5c435d4b209630e2d2ebb79906c984685e78635078b672e03c89df35
DOLLY_OPENSSL_VERSION=3.5.3
DOLLY_OPENSSL_URL='https://github.com/openssl/openssl/releases/download/openssl-3.5.3/openssl-3.5.3.tar.gz'
DOLLY_OPENSSL_SHA256=c9489d2abcf943cdc8329a57092331c598a402938054dc3a22218aea8a8ec3bf
DOLLY_SIMDUTF_VERSION=7.4.0
DOLLY_SIMDUTF_URL='https://github.com/simdutf/simdutf/archive/refs/tags/v7.4.0.tar.gz'
DOLLY_SIMDUTF_SHA256=8fd729ebfd5ec56cb0395bcc176c4801e1f8a0ea834d166d52279d7b9e801283
DOLLY_SIMDJSON_VERSION=4.2.4
DOLLY_SIMDJSON_URL='https://github.com/simdjson/simdjson/archive/refs/tags/v4.2.4.tar.gz'
DOLLY_SIMDJSON_SHA256=6f942d018561a6c30838651a386a17e6e4abbfc396afd0f62740dea1810dedea
DOLLY_FAST_FLOAT_VERSION=8.1.0
DOLLY_FAST_FLOAT_URL='https://github.com/fastfloat/fast_float/archive/refs/tags/v8.1.0.tar.gz'
DOLLY_FAST_FLOAT_SHA256=4bfabb5979716995090ce68dce83f88f99629bc17ae280eae79311c5340143e1
DOLLY_MIMALLOC_VERSION=2.2.7
DOLLY_MIMALLOC_URL='https://github.com/microsoft/mimalloc/archive/refs/tags/v2.2.7.tar.gz'
DOLLY_MIMALLOC_SHA256=8e0ed89907a681276bff2e49e9a048b47ba51254ab60daf6b3c220acac456a95
DOLLY_LIBTOMMATH_VERSION=1.3.0
DOLLY_LIBTOMMATH_URL='https://github.com/libtom/libtommath/releases/download/v1.3.0/ltm-1.3.0.tar.xz'
DOLLY_LIBTOMMATH_SHA256=296272d93435991308eb73607600c034b558807a07e829e751142e65ccfa9d08
DOLLY_LIBEDIT_VERSION=20240808-3.1
DOLLY_LIBEDIT_URL='https://thrysoee.dk/editline/libedit-20240808-3.1.tar.gz'
DOLLY_LIBEDIT_SHA256=5f0573349d77c4a48967191cdd6634dd7aa5f6398c6a57fe037cc02696d6099f
# The browser's: Skia at the commit vcpkg's port 144 pins, ANGLE's headers at Ladybird's overlay
# port, and the libraries its vcpkg.json names, at their pinned versions.
DOLLY_SKIA_COMMIT=ee20d565acb08dece4a32e3f209cdd41119015ca
DOLLY_SKIA_URL='https://github.com/google/skia/archive/ee20d565acb08dece4a32e3f209cdd41119015ca.tar.gz'
DOLLY_SKIA_SHA256=8ff4c6b0a592ee8013d697c074d3c1989b581e9e22152d2839a12db1726bfce2
DOLLY_ANGLE_COMMIT=79ac1a8cd767a32cce6401203e20c4bd4ca4d539
DOLLY_ANGLE_URL='https://github.com/google/angle/archive/79ac1a8cd767a32cce6401203e20c4bd4ca4d539.tar.gz'
DOLLY_ANGLE_SHA256=89e6ddc439215d2a808d78e19217c934937c5dcc288fdc606e6aceb05cbcf991
DOLLY_LIBPSL_VERSION=0.21.5
DOLLY_LIBPSL_URL='https://github.com/rockdaboot/libpsl/releases/download/0.21.5/libpsl-0.21.5.tar.gz'
DOLLY_LIBPSL_SHA256=1dcc9ceae8b128f3c0b3f654decd0e1e891afc6ff81098f227ef260449dae208
DOLLY_WOFF2_VERSION=1.0.2
DOLLY_WOFF2_URL='https://github.com/google/woff2/archive/refs/tags/v1.0.2.tar.gz'
DOLLY_WOFF2_SHA256=add272bb09e6384a4833ffca4896350fdb16e0ca22df68c0384773c67a175594
DOLLY_LIBWEBP_VERSION=1.6.0
DOLLY_LIBWEBP_URL='https://github.com/webmproject/libwebp/archive/refs/tags/v1.6.0.tar.gz'
DOLLY_LIBWEBP_SHA256=93a852c2b3efafee3723efd4636de855b46f9fe1efddd607e1f42f60fc8f2136
DOLLY_LIBAVIF_VERSION=1.3.0
DOLLY_LIBAVIF_URL='https://github.com/AOMediaCodec/libavif/archive/refs/tags/v1.3.0.tar.gz'
DOLLY_LIBAVIF_SHA256=0a545e953cc049bf5bcf4ee467306a2f113a75110edf59e61248873101cd26c1
DOLLY_DAV1D_VERSION=1.5.1
DOLLY_DAV1D_URL='https://downloads.videolan.org/pub/videolan/dav1d/1.5.1/dav1d-1.5.1.tar.xz'
DOLLY_DAV1D_SHA256=401813f1f89fa8fd4295805aa5284d9aed9bc7fc1fdbe554af4292f64cbabe21
DOLLY_LIBJXL_VERSION=0.11.1
DOLLY_LIBJXL_URL='https://github.com/libjxl/libjxl/archive/refs/tags/v0.11.1.tar.gz'
DOLLY_LIBJXL_SHA256=1492dfef8dd6c3036446ac3b340005d92ab92f7d48ee3271b5dac1d36945d3d9
DOLLY_HIGHWAY_VERSION=1.4.0
DOLLY_HIGHWAY_URL='https://github.com/google/highway/archive/refs/tags/1.4.0.tar.gz'
DOLLY_HIGHWAY_SHA256=e72241ac9524bb653ae52ced768b508045d4438726a303f10181a38f764a453c
# Little CMS, the colour management libjxl takes in place of skcms, which its archive leaves out.
DOLLY_LCMS2_VERSION=2.17
DOLLY_LCMS2_URL='https://github.com/mm2/Little-CMS/releases/download/lcms2.17/lcms2-2.17.tar.gz'
DOLLY_LCMS2_SHA256=d11af569e42a1baa1650d20ad61d12e41af4fead4aa7964a01f93b08b53ab074
# libpng with the animated PNG patch, as vcpkg's apng feature builds it: Ladybird requires APNG.
DOLLY_LADYBIRD_LIBPNG_VERSION=1.6.50
DOLLY_LADYBIRD_LIBPNG_URL='https://download.sourceforge.net/libpng/libpng-1.6.50.tar.xz'
DOLLY_LADYBIRD_LIBPNG_SHA256=4df396518620a7aa3651443e87d1b2862e4e88cad135a8b93423e01706232307
DOLLY_LIBPNG_APNG_URL='https://downloads.sourceforge.net/project/libpng-apng/libpng16/1.6.50/libpng-1.6.50-apng.patch.gz'
DOLLY_LIBPNG_APNG_SHA256=687ddc0c7cb128a3ea58e159b5129252537c27ede0c32a93f11f03127f0c0165
DOLLY_SDL3_VERSION=3.2.28
DOLLY_SDL3_URL='https://github.com/libsdl-org/SDL/releases/download/release-3.2.28/SDL3-3.2.28.tar.gz'
DOLLY_SDL3_SHA256=1330671214d146f8aeb1ed399fc3e081873cdb38b5189d1f8bb6ab15bbc04211
DOLLY_LADYBIRD_WUFFS_VERSION=0.3.4
DOLLY_LADYBIRD_WUFFS_URL='https://github.com/google/wuffs-mirror-release-c/archive/refs/tags/v0.3.4.tar.gz'
DOLLY_LADYBIRD_WUFFS_SHA256=d1c1e269ddbcef7c0452f8b9f645a4cb78b149f4bc679552d43b50fc41b549c3
# The HSTS preload list LibHTTP compiles in (upstream's build downloads Chromium's main), at
# Chromium's release that demos/chromium pins.
DOLLY_HSTS_PRELOAD_URL='https://raw.githubusercontent.com/chromium/chromium/158.0.8127.36/net/http/transport_security_state_static.json'
DOLLY_HSTS_PRELOAD_SHA256=d132107cad8e71df05e39b042a23843ea1eba648f8206f42ab59e070e2d2486c
