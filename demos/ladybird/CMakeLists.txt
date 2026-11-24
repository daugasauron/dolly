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
set(LADYBIRD_DEPS "/tmp/ladybird/deps" CACHE PATH "Their sources")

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
dolly_dependency(FastFloat::fast_float INCLUDE ${LADYBIRD_DEPS}/fast_float/include)
dolly_dependency(fmt::fmt LIBS fmt)
dolly_dependency(simdutf::simdutf INCLUDE ${LADYBIRD_DEPS}/simdutf/include LIBS ${LADYBIRD_PREFIX}/lib/libsimdutf.a)
dolly_dependency(simdjson::simdjson INCLUDE ${LADYBIRD_DEPS}/simdjson/singleheader LIBS ${LADYBIRD_PREFIX}/lib/libsimdjson.a)
dolly_dependency(mimalloc INCLUDE ${LADYBIRD_DEPS}/mimalloc/include)
dolly_dependency(PkgConfig::libtommath INCLUDE ${LADYBIRD_DEPS}/ltm LIBS ${LADYBIRD_PREFIX}/lib/libtommath.a)
dolly_dependency(OpenSSL::Crypto INCLUDE ${LADYBIRD_DEPS}/openssl/include)
foreach(part uc i18n data)
  dolly_dependency(ICU::${part} INCLUDE ${LADYBIRD_PREFIX}/include LIBS ${LADYBIRD_PREFIX}/lib/libicu${part}.a
    DEFINES U_STATIC_IMPLEMENTATION)
endforeach()
dolly_dependency(PkgConfig::LIBEDIT INCLUDE ${LADYBIRD_PREFIX}/include LIBS ${LADYBIRD_PREFIX}/lib/libedit.a terminfo)

# LibCore names LibURL, of which js links nothing: the browser's build adds it.
add_library(LibURL INTERFACE)
add_library(JSClangPlugin INTERFACE)
add_library(GenericClangPlugin INTERFACE)

include_directories(${LADYBIRD_SOURCE_DIR} ${LADYBIRD_SOURCE_DIR}/Libraries ${CMAKE_BINARY_DIR}
  ${CMAKE_BINARY_DIR}/Libraries)
include(rust_crate)
include(targets)

add_subdirectory(AK)
foreach(library Core Crypto FileSystem GC JS Main Regex Sync Syntax TextCodec Threading Unicode)
  add_subdirectory(Libraries/Lib${library})
endforeach()

ladybird_utility(js SOURCES Utilities/js.cpp LIBS LibCrypto LibJS LibMain LibTextCodec LibGC PkgConfig::LIBEDIT)
# Each Rust archive carries the standard library: upstream links them so on Linux and the BSDs.
target_link_options(js PRIVATE -Wl,--allow-multiple-definition)
