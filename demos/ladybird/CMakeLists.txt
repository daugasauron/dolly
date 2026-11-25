# Dolly's top level of Ladybird's tree, in place of upstream's (README.md): upstream's libraries
# and their own CMakeLists.txt, with the dependencies Dolly builds named here, where upstream's
# check_for_dependencies.cmake asks for every dependency of the browser.
cmake_minimum_required(VERSION 3.25)
project(ladybird VERSION 0.1.0 LANGUAGES C CXX)

set(LADYBIRD_SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
list(APPEND CMAKE_MODULE_PATH "${LADYBIRD_SOURCE_DIR}/Meta/CMake")
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_CXX_SCAN_FOR_MODULES OFF)
set(BUILD_SHARED_LIBS OFF)
set(CMAKE_SKIP_INSTALL_RULES ON)
set(LADYBIRD_PREFIX "/tmp/ladybird/prefix" CACHE PATH "Where the dependencies Dolly builds are")

# Upstream's options (compile_options.cmake) that Dolly's driver takes, and its macros libraries call.
macro(add_cxx_compile_options)
  add_compile_options(${ARGN})
endmacro()
macro(add_cxx_compile_definitions)
  add_compile_definitions(${ARGN})
endmacro()
add_compile_options(-fno-exceptions -fsigned-char -ffp-contract=off -pthread
  "SHELL:-Xclang -ftrivial-auto-var-init=zero" "SHELL:-Xclang -fconstexpr-steps=16777216"
  -Wno-user-defined-literals -Wno-unknown-warning-option -Wno-invalid-offsetof -Wno-c23-extensions
  -Wno-unqualified-std-cast-call -Wno-implicit-const-int-float-conversion -Wno-unused-command-line-argument)
add_link_options(-pthread)
# Clang has no _Float16 for WebAssembly: __fp16 computed as half is the same IEEE binary16.
add_compile_definitions(_Float16=__fp16 __FLT16_MANT_DIG__=11 __FLT16_MAX_EXP__=16 __FLT16_MAX__=6.5504e+4F
  __FLT16_MIN__=6.103515625e-5F __FLT16_DENORM_MIN__=5.9604644775390625e-8F __FLT16_EPSILON__=9.765625e-4F)
add_compile_options("SHELL:-Xclang -fnative-half-type" "SHELL:-Xclang -fnative-half-arguments-and-returns")
# A threaded program's malloc in Dolly is mimalloc already: AK takes the system allocator
# (upstream's path for sanitizer builds), where a second mimalloc would define its names twice.
add_compile_definitions(AK_USE_SYSTEM_ALLOCATOR_INSTRUMENTED=1)

find_package(Python3 REQUIRED COMPONENTS Interpreter)

function(dolly_dependency name)
  cmake_parse_arguments(PARSE_ARGV 1 ARG "" "" "INCLUDE;LIBS;DEFINES")
  add_library(${name} INTERFACE IMPORTED GLOBAL)
  set_target_properties(${name} PROPERTIES INTERFACE_INCLUDE_DIRECTORIES "${ARG_INCLUDE}"
    INTERFACE_LINK_LIBRARIES "${ARG_LIBS}" INTERFACE_COMPILE_DEFINITIONS "${ARG_DEFINES}")
endfunction()
dolly_dependency(Threads::Threads)
dolly_dependency(FastFloat::fast_float INCLUDE ${LADYBIRD_PREFIX}/include)
dolly_dependency(fmt::fmt LIBS fmt)
dolly_dependency(simdutf::simdutf INCLUDE ${LADYBIRD_PREFIX}/include LIBS ${LADYBIRD_PREFIX}/lib/libsimdutf.a)
dolly_dependency(simdjson::simdjson INCLUDE ${LADYBIRD_PREFIX}/include LIBS ${LADYBIRD_PREFIX}/lib/libsimdjson.a)
dolly_dependency(mimalloc INCLUDE ${LADYBIRD_PREFIX}/include)
dolly_dependency(PkgConfig::libtommath INCLUDE ${LADYBIRD_PREFIX}/include LIBS ${LADYBIRD_PREFIX}/lib/libtommath.a)
dolly_dependency(OpenSSL::Crypto INCLUDE ${LADYBIRD_PREFIX}/include)
foreach(part uc i18n data)
  dolly_dependency(ICU::${part} INCLUDE ${LADYBIRD_PREFIX}/include LIBS ${LADYBIRD_PREFIX}/lib/libicu${part}.a
    DEFINES U_STATIC_IMPLEMENTATION)
endforeach()
dolly_dependency(PkgConfig::LIBEDIT INCLUDE ${LADYBIRD_PREFIX}/include LIBS ${LADYBIRD_PREFIX}/lib/libedit.a terminfo)

option(ENABLE_GUI_TARGETS "The browser: upstream's GUI libraries, its helper processes and its GTK front end" OFF)
if (ENABLE_GUI_TARGETS)
  # Static libraries name what they link through pkg-config's private fields.
  set(PKG_CONFIG_ARGN --static)
  find_package(PkgConfig REQUIRED)
  foreach(module LIBPSL:libpsl WOFF2:libwoff2dec Jxl:libjxl AVCODEC:libavcodec AVFORMAT:libavformat AVUTIL:libavutil
                 LIBSWRESAMPLE:libswresample GTK4:gtk4 LIBADWAITA:libadwaita-1 harfbuzz:harfbuzz Fontconfig:fontconfig
                 WEBP:libwebp WEBPDEMUX:libwebpdemux WEBPMUX:libwebpmux WEBPDECODER:libwebpdecoder AVIF:libavif PNG:libpng16
                 SDL3:sdl3)
    string(REPLACE ":" ";" pair ${module})
    list(GET pair 0 prefix)
    list(GET pair 1 name)
    pkg_check_modules(${prefix} REQUIRED IMPORTED_TARGET ${name})
  endforeach()
  dolly_dependency(harfbuzz LIBS PkgConfig::harfbuzz)
  dolly_dependency(Fontconfig::Fontconfig LIBS PkgConfig::Fontconfig)
  dolly_dependency(WebP::webp LIBS PkgConfig::WEBP)
  dolly_dependency(WebP::webpdemux LIBS PkgConfig::WEBPDEMUX)
  dolly_dependency(WebP::libwebpmux LIBS PkgConfig::WEBPMUX)
  dolly_dependency(WebP::webpdecoder LIBS PkgConfig::WEBPDECODER)
  dolly_dependency(avif LIBS PkgConfig::AVIF)
  dolly_dependency(PNG::PNG LIBS PkgConfig::PNG)
  dolly_dependency(SDL3::SDL3 LIBS PkgConfig::SDL3)
  dolly_dependency(JPEG::JPEG LIBS jpeg)
  dolly_dependency(ZLIB::ZLIB LIBS z)
  dolly_dependency(SQLite3::SQLite3 LIBS sqlite3)
  dolly_dependency(LibXml2::LibXml2 INCLUDE /usr/include/libxml2 LIBS xml2)
  dolly_dependency(CURL::libcurl LIBS curl)
  dolly_dependency(OpenSSL::SSL INCLUDE ${LADYBIRD_PREFIX}/include LIBS ${LADYBIRD_PREFIX}/lib/libssl.a)
  set_target_properties(OpenSSL::Crypto PROPERTIES INTERFACE_LINK_LIBRARIES ${LADYBIRD_PREFIX}/lib/libcrypto.a)
  dolly_dependency(skia INCLUDE ${LADYBIRD_PREFIX}/include/skia LIBS ${LADYBIRD_PREFIX}/lib/libskia.a
    DEFINES SK_R32_SHIFT=16 SK_GANESH SK_DISABLE_LEGACY_NONCONST_SERIAL_PROCS)
  # ANGLE's headers; the EGL is Mesa's here, which exports no GL function: the GL ES functions
  # LibWeb's WebGL calls (off on this platform) go through eglGetProcAddress (gles-entry-points.py).
  add_custom_command(OUTPUT ${CMAKE_BINARY_DIR}/gles-entry-points.cpp
    COMMAND Python3::Interpreter ${LADYBIRD_SOURCE_DIR}/gles-entry-points.py
      ${LADYBIRD_SOURCE_DIR}/Libraries/LibWeb/WebGL/GLFunctions.json ${CMAKE_BINARY_DIR}/gles-entry-points.cpp
    DEPENDS ${LADYBIRD_SOURCE_DIR}/gles-entry-points.py ${LADYBIRD_SOURCE_DIR}/Libraries/LibWeb/WebGL/GLFunctions.json)
  add_library(gles-entry-points STATIC ${CMAKE_BINARY_DIR}/gles-entry-points.cpp)
  target_include_directories(gles-entry-points PRIVATE ${LADYBIRD_PREFIX}/include)
  dolly_dependency(PkgConfig::angle INCLUDE ${LADYBIRD_PREFIX}/include LIBS gles-entry-points EGL gallium_dri)
  set(ANGLE_TARGETS PkgConfig::angle)
  set(WUFFS_INCLUDE_DIR ${LADYBIRD_PREFIX}/include)
  set(HAS_FONTCONFIG ON)
  set(LIBPNG_HAS_APNG ON)
  add_compile_definitions(USE_FONTCONFIG=1)
  set(LADYBIRD_GUI_FRAMEWORK Gtk)
  # A WebAssembly program makes no machine code: LibWasm interprets a page's modules.
  set(ENABLE_CRANELIFT_JIT OFF)
  include(GNUInstallDirs)
else()
  # LibCore names LibURL, of which js links nothing: the browser's build adds it.
  add_library(LibURL INTERFACE)
endif()
add_library(JSClangPlugin INTERFACE)
add_library(GenericClangPlugin INTERFACE)

include_directories(${LADYBIRD_SOURCE_DIR} ${LADYBIRD_SOURCE_DIR}/Libraries ${LADYBIRD_SOURCE_DIR}/Services
  ${CMAKE_BINARY_DIR} ${CMAKE_BINARY_DIR}/Libraries ${CMAKE_BINARY_DIR}/Services)
include(rust_crate)
include(targets)

add_subdirectory(AK)
foreach(library Core Crypto FileSystem GC JS Main Regex Sync Syntax TextCodec Threading Unicode)
  add_subdirectory(Libraries/Lib${library})
endforeach()

if (ENABLE_GUI_TARGETS)
  foreach(library Compress DNS Database HTTP IPC Requests Sandbox TLS URL Wasm WebSocket XML Gfx ImageDecoders
                  ImageDecoderClient Media Web DevTools WebView)
    add_subdirectory(Libraries/Lib${library})
  endforeach()
  # LibWeb's generated bindings set up each realm (a window's, and each SVG image's document's) in a few
  # huge initializers, WindowGlobalMixin's 410 kB of Wasm among them. Chrome's V8 optimizes each on a
  # thread of its own at about 0.5 GB for a second, and htmx.org's SVGs set five going at once (1.9 GB
  # more, the tab past the test slot's 6 GB): built for size.
  get_target_property(libweb_sources LibWeb SOURCES)
  list(FILTER libweb_sources INCLUDE REGEX "^${CMAKE_BINARY_DIR}/Libraries/LibWeb/Bindings/[^/]+\\.cpp$")
  set_source_files_properties(${libweb_sources} TARGET_DIRECTORY LibWeb PROPERTIES COMPILE_OPTIONS -Os)
  add_subdirectory(Services)
  add_subdirectory(UI)
  # The helpers are threads of the browser's process on Dolly (ladybird-dolly.patch,
  # LibWebView/Process.cpp): each helper program's sources go into it, its entry renamed.
  foreach(service WebContent RequestServer ImageDecoder WebWorker Compositor)
    string(TOLOWER ${service} name)
    get_target_property(sources ${service} SOURCES)
    list(TRANSFORM sources PREPEND ${LADYBIRD_SOURCE_DIR}/Services/${service}/)
    get_target_property(libraries ${service} LINK_LIBRARIES)
    add_library(dolly-${name}-main OBJECT ${sources})
    target_compile_definitions(dolly-${name}-main PRIVATE ladybird_main=dolly_${name}_main)
    target_link_libraries(dolly-${name}-main PRIVATE ${libraries})
    if (TARGET ladybird)
      target_link_libraries(ladybird PRIVATE dolly-${name}-main ${libraries})
    endif()
  endforeach()
  # GObject's pkg-config file adds --dolly-cast-emulation (wasm-opt --fpcast-emu after the link, for
  # GTK's calls through function pointers cast to other types): Dollyfile-ladybird runs the pass with
  # the spill instead, a separate step of less memory than the link's.
  foreach(target GTK4 LIBADWAITA)
    foreach(property INTERFACE_LINK_OPTIONS INTERFACE_LINK_LIBRARIES)
      get_target_property(options PkgConfig::${target} ${property})
      if (options)
        list(REMOVE_ITEM options --dolly-cast-emulation)
        set_target_properties(PkgConfig::${target} PROPERTIES ${property} "${options}")
      endif()
    endforeach()
  endforeach()
  if (TARGET ladybird)
    # Local sockets are sockets@0's, whose client defines libc's socket functions.
    target_link_libraries(ladybird PRIVATE dolly-sockets)
    # libadwaita's resources are registered by constructors that wasm-ld keeps only for objects
    # something keeps, which an export does (as gtk4-check links it).
    target_link_options(ladybird PRIVATE -Wl,--export=adw_get_resource -Wl,--export=adw_stylesheet_get_resource)
    target_link_options(ladybird PRIVATE -Wl,--allow-multiple-definition)
  endif()
endif()

ladybird_utility(js SOURCES Utilities/js.cpp LIBS LibCrypto LibJS LibMain LibTextCodec LibGC PkgConfig::LIBEDIT)
# Each Rust archive carries the standard library: upstream links them so on Linux and the BSDs.
target_link_options(js PRIVATE -Wl,--allow-multiple-definition)
