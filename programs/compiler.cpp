#include <algorithm>
#include <cerrno>
#include <cstdlib>
#include <cstdio>
#include <cstring>
#include <dirent.h>
#include <limits.h>
#include <spawn.h>
#include <sys/wait.h>
#include <map>
#include <memory>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include <clang/Basic/Diagnostic.h>
#include <clang/Basic/DiagnosticIDs.h>
#include <clang/Basic/DiagnosticOptions.h>
#include <clang/CodeGen/ObjectFilePCHContainerWriter.h>
#include <clang/Frontend/CompilerInstance.h>
#include <clang/Frontend/CompilerInvocation.h>
#include <clang/Frontend/TextDiagnosticBuffer.h>
#include <clang/FrontendTool/Utils.h>
#include <clang/Serialization/ObjectFilePCHContainerReader.h>
#include <clang/Serialization/PCHContainerOperations.h>
#include <lld/Common/Driver.h>
#include <llvm/ADT/ArrayRef.h>
#include <llvm/ADT/STLExtras.h>
#include <llvm/ADT/SmallString.h>
#include <llvm/ADT/SmallVector.h>
#include <llvm/ADT/StringExtras.h>
#include <llvm/BinaryFormat/Wasm.h>
#include <llvm/Object/Archive.h>
#include <llvm/Object/ArchiveWriter.h>
#include <llvm/Object/Wasm.h>
#include <llvm/Support/Error.h>
#include <llvm/Support/CommandLine.h>
#include <llvm/Support/FileSystem.h>
#include <llvm/Support/MemoryBuffer.h>
#include <llvm/Support/Path.h>
#include <llvm/Support/StringSaver.h>
#include <llvm/Support/TargetSelect.h>
#include <llvm/Support/VirtualFileSystem.h>
#include <llvm/Support/VirtualOutputBackends.h>
#include <llvm/Support/VirtualOutputFile.h>
#include <llvm/Support/raw_ostream.h>

#include "commands/toolchain.h"

#include "dolly-kernel-plugin-abi-digest.h"
#include "dolly-process-abi-digest.h"

extern char **environ;

LLD_HAS_DRIVER(wasm)

namespace {

constexpr const char *kTriple = "wasm64-unknown-dolly";
constexpr const char *kKernelContractPath =
    "/usr/lib/dolly/dolly-kernel-plugin-0.wasm";
// What a link takes, built inside Dolly from source: Dolly's libc, the
// compiler's builtins and the host modules' clients by the bootstrap, the C++
// runtime by system-build (docs/sources.md).
constexpr const char *kProcessSysroot = "/usr/lib/dolly/process";
constexpr const char *kBuiltins = "/usr/lib/dolly/process/libclang_rt.builtins.a";
// The libc's ABI (DOLLY_LIBC_ABI, the SHA-256 of its layouts, system calls and
// target), which a program and a module carry as dolly.libc: dso@0 loads a
// module into a program only when the two are the same.
constexpr const char *kLibcAbi = "/usr/lib/dolly/process/libc.abi";
// The libc's public names (libc/interface.txt), which a host of modules exports.
constexpr const char *kLibcSymbols = "/usr/lib/dolly/process/libc.symbols";
// The process contract (abi/dolly-process-0.wat), whose memory import holds the
// largest memory a program may declare: what a link asks for.
constexpr const char *kProcessContract =
    "/usr/lib/dolly/process/dolly-process-0.wasm";
constexpr uint64_t kProcessInitialMemoryPages = 256;
constexpr uint64_t kWasmPageBytes = 65536;

enum class DebugInfoKind {
  None,
  LineTables,
  Full,
};

// Clang's driver state for its floating-point options, which it renders into
// cc1's (RenderFloatingPointOptions); the defaults are cc1's own.
struct FloatingPoint {
  bool honor_infinities = true, honor_nans = true, approximate_functions = false,
       associative = false, reciprocal = false, signed_zeros = true, trapping = false,
       basic_complex_range = false, rounding = false;
  std::string contract, exception_behavior;
  void fast(bool on) {
    honor_infinities = honor_nans = signed_zeros = !on;
    approximate_functions = associative = reciprocal = basic_complex_range = on;
    contract = on ? "fast" : "";
    if (on) trapping = rounding = false, exception_behavior.clear();
  }
};

struct DriverOptions {
  bool compile_only = false;
  bool assembly = false;
  bool preprocess_only = false;
  bool dump_macros = false;
  bool linker_version = false;
  bool print_search_dirs = false;
  bool dependency_output = false;
  bool include_system_dependencies = false;
  bool phony_dependencies = false;
  bool end_options = false;
  bool exceptions_disabled = false;
  bool optimization_selected = false;
  bool export_dynamic = false;
  bool kernel_plugin = false;
  bool kernel = false;
  bool shared_library = false;
  bool link_cxx_runtime = false;
  bool no_standard_cxx_runtime = false;
  bool pic = true;
  bool standard_selected = false;
  bool unsigned_char = false;
  bool pthread = false;
  bool cast_emulation = false;
  bool strip_all = false;
  bool no_standard_includes = false;
  bool no_standard_cxx_includes = false;
  int stack_protector = 0;
  std::string lto;
  FloatingPoint floating_point;
  std::string thread_model;
  DebugInfoKind debug_info = DebugInfoKind::None;
  bool limited_debug_info = false;
  std::string output;
  std::string forced_language;
  std::string dependency_file;
  std::string dependency_target;
  std::vector<std::string> frontend_options;
  std::vector<std::string> inputs;
  // A linker option holds its place on the link line, as Clang gives it: among
  // the inputs, where --whole-archive or -Bstatic applies to those after it.
  struct LinkerOption { size_t inputs_before; std::string text; };
  std::vector<LinkerOption> linker_options;
  void linker_option(const std::string &text) { linker_options.push_back({inputs.size(), text}); }
};

struct LoadedWasm {
  std::unique_ptr<llvm::MemoryBuffer> bytes;
  std::unique_ptr<llvm::object::WasmObjectFile> object;
};

bool starts_with(const std::string &text, const char *prefix) {
  return text.rfind(prefix, 0) == 0;
}

bool ends_with(const std::string &text, const char *suffix) {
  const size_t suffix_length = std::strlen(suffix);
  return text.size() >= suffix_length &&
         text.compare(text.size() - suffix_length, suffix_length, suffix) == 0;
}

bool is_language(const std::string &language) {
  return language == "c" || language == "c++";
}

bool is_linker_option(const std::string &argument) {
  return starts_with(argument, "-L") || starts_with(argument, "-l");
}

bool is_implicit_process_runtime_library(const std::string &name) {
  return name == "c" || name == "m" || name == "dl" || name == "rt" ||
      name == "pthread" || name == "util";
}

void add_library(DriverOptions &options, const std::string &name,
                 std::vector<std::string> &arguments) {
  if (name == "c++" || name == "c++abi") {
    options.link_cxx_runtime = true;
  } else if (!is_implicit_process_runtime_library(name)) {
    arguments.push_back("-l" + name);
  }
}

// Like Clang, classify inputs by suffix: C, C++ and assembly sources are compiled and
// every other input (objects, archives, shared objects, unknown files) is
// passed to the linker. `-x` selects the language of non-object inputs.
std::string source_language(const std::string &input, int default_language,
                            const std::string &forced_language) {
  if (is_linker_option(input) || ends_with(input, ".o") || ends_with(input, ".a")) {
    return "";
  }
  if (!forced_language.empty()) return forced_language;
  if (input == "-" || ends_with(input, ".c")) {
    return default_language == DOLLY_TOOLCHAIN_CXX ? "c++" : "c";
  }
  for (const char *suffix : {".cc", ".cp", ".cpp", ".cxx", ".c++", ".C", ".CPP"}) {
    if (ends_with(input, suffix)) return "c++";
  }
  if (ends_with(input, ".S") || ends_with(input, ".sx")) return "assembler-with-cpp";
  if (ends_with(input, ".s")) return "assembler";
  return "";
}

std::string input_stem(const std::string &input) {
  const llvm::StringRef name = llvm::sys::path::filename(input);
  return name.substr(0, name.rfind('.')).str();
}

std::string dependency_file(const DriverOptions &options, const std::string &source) {
  if (!options.dependency_file.empty()) return options.dependency_file;
  if (options.output.empty()) return input_stem(source) + ".d";
  llvm::SmallString<128> path(options.output);
  llvm::sys::path::replace_extension(path, "d");
  return path.str().str();
}

std::string dependency_target(const DriverOptions &options, const std::string &source) {
  if (!options.dependency_target.empty()) return options.dependency_target;
  return options.output.empty() ? input_stem(source) + ".o" : options.output;
}

// Concurrent compilers share /tmp, so scratch files are named by a hash of the
// absolute output path.
std::string temporary_path(const std::string &output, size_t index,
                           const char *suffix) {
  llvm::SmallString<256> absolute(output);
  llvm::sys::fs::make_absolute(absolute);
  char path[128];
  std::snprintf(path, sizeof(path), "/tmp/dolly-cc-%016llx-%zu%s",
                static_cast<unsigned long long>(llvm::xxh3_64bits(absolute.str())),
                index, suffix);
  return path;
}

// wasm-ld names a module after the file it writes (the name section), so a link
// is staged under the output's own name, alone in a scratch directory: the same
// name wherever the output goes (pip builds in a random directory). The
// directory goes, with what is left in it, when the link is done.
struct StagedLink {
  std::string directory, file;
  StagedLink(std::string scratch, const std::string &output)
      : directory(std::move(scratch)),
        file(directory + "/" + llvm::sys::path::filename(output).str()) {
    std::remove(file.c_str());
    llvm::sys::fs::create_directory(directory);
  }
  ~StagedLink() {
    std::remove(file.c_str());
    llvm::sys::fs::remove(directory);
  }
};

void print_help(const char *program, int driver_mode) {
  if (driver_mode == DOLLY_TOOLCHAIN_LD) {
    std::printf("usage: %s [-o FILE] [-L DIR] [-l NAME] INPUT.o|INPUT.a...\n",
                program);
    return;
  }
  if (driver_mode == DOLLY_TOOLCHAIN_AR) {
    std::printf("usage: %s rcs|cq ARCHIVE MEMBER.o...\n       %s s ARCHIVE\n", program, program);
    return;
  }
  std::printf(
      "usage: %s [OPTIONS] INPUT...\n"
      "  -c                 compile one source file without linking\n"
      "  -S                 compile one source file to WebAssembly assembly text\n"
      "  -E                 preprocess one source file without compiling\n"
      "  -dM                print macro definitions in -E mode\n"
      "  -P                 omit line markers from preprocessor output\n"
      "  -shared            build a process-local shared object\n"
      "  --dolly-kernel-plugin\n"
      "                     build the explicitly privileged display plugin\n"
      "  --dolly-kernel     link Dolly's kernel (Dollyfile-kernel): memory imported,\n"
      "                     no entry, the libc's system calls its own\n"
      "  -rdynamic          host shared objects: export the program's symbols and\n"
      "                     load them with dlopen (needs REQUIRES HOST dso@0)\n"
      "  -o FILE            write the object or executable to FILE\n"
      "  -L DIR, -l NAME    link libNAME.a from DIR; /usr/lib is searched after\n"
      "                     the -L directories.\n"
      "                     <dolly/NAME.h> host clients (libdolly-NAME.a in\n"
      "                     /usr/lib/dolly/process) and libc are linked without -l\n"
      "  -Wl,ARG[,ARG], -Xlinker ARG\n"
      "                     pass ARG to the linker (wasm-ld)\n"
      "  -pthread           link the thread runtime (pthreads, C++ threads)\n"
      "  --dolly-cast-emulation\n"
      "                     after the link, make calls through pointers cast to\n"
      "                     other function types work (wasm-opt --fpcast-emu, of\n"
      "                     the binaryen package): GObject programs make them.\n"
      "                     Such a program loads only -shared libraries linked so\n"
      "  -flto[=thin]       compile to LLVM bitcode, which the link compiles\n"
      "  -x c|c++           override source language\n"
      "  -std=STANDARD      select a C or C++ language standard\n"
      "  -O0|-O1|-O2|-O3|-Os|-Oz\n"
      "                     select optimization level\n"
      "  -I DIR, -D NAME, -U NAME, -include FILE\n"
      "                     pass a preprocessing option\n"
      "  -funsigned-char    use unsigned plain char\n"
      "  -fexceptions       enable C++ exception throwing and catching\n"
      "  -fno-exceptions    compile C++ without exception throwing or catching\n"
      "  -fno-rtti          compile C++ without runtime type information\n"
      "  -Wall, -Wextra, -Werror, -Wno-NAME\n"
      "                     configure diagnostics\n"
      "  --help             display this help\n"
      "  --version          display the embedded toolchain version\n"
      "  --print-search-dirs display target program and library search paths\n",
      program);
}

// The linker arguments of one -Wl,ARG,ARG or of consecutive -Xlinker ARG.
void add_linker_arguments(DriverOptions &options, const std::vector<std::string> &values) {
  for (size_t index = 0; index < values.size(); index++) {
    std::string option = values[index];
    if (option == "-l" && index + 1 < values.size()) option += values[++index];
    if (starts_with(option, "-l") && option.size() > 2) {
      add_library(options, option.substr(2), options.inputs);
    } else if (option == "-h") {
      // GNU ld's short soname spelling; wasm-ld names the module with it.
      options.linker_option("--soname");
    } else if (starts_with(option, "-h")) {
      options.linker_option("--soname=" + option.substr(2));
    } else if (option == "--version" || option == "-v") {
      options.linker_version = true;
    } else if (option == "--start-group" || option == "--end-group") {
      // wasm-ld rescans archives without GNU ld's group delimiters.
    } else if (option == "--version-script" || starts_with(option, "--version-script=")) {
      // ELF symbol versions, which WebAssembly has not; Emscripten's emcc
      // drops the option too. Its file follows as the next ARG or after '='.
      if (option == "--version-script") index++;
    } else if (!option.empty() && option != "--no-as-needed" &&
               option != "--as-needed" && option != "--no-undefined" &&
               option != "--allow-shlib-undefined") {
      // Dolly links no ELF shared libraries, so these policies have no
      // meaning; the typed import validation after linking decides.
      options.linker_option(option);
    }
  }
}

bool take_option_value(int argc, const char *const *argv, int &index,
                       const char *option, std::string &value) {
  if (index + 1 >= argc) {
    std::fprintf(stderr, "%s: %s requires an argument\n", argv[0], option);
    return false;
  }
  value = argv[++index];
  return true;
}

int parse_driver_options(int argc, const char *const *argv, DriverOptions &options,
                         int driver_mode) {
  for (int index = 1; index < argc; index++) {
    std::string argument = argv[index];
    if (options.end_options) {
      options.inputs.push_back(argument);
    } else if (argument == "--") {
      options.end_options = true;
    } else if (argument == "--help") {
      print_help(argv[0], driver_mode);
      return 1;
    } else if (argument == "--version") {
      std::printf("dolly toolchain: Clang/LLD 24, %s\n", kTriple);
      return 1;
    } else if (argument == "-dumpmachine") {
      std::puts(kTriple);
      return 1;
    } else if (argument == "--print-search-dirs" || argument == "-print-search-dirs") {
      options.print_search_dirs = true;
    } else if (argument == "-c") {
      options.compile_only = true;
    } else if (argument == "-S") {
      // Read, not assembled: there is no WebAssembly assembler (libffi greps
      // it for .hidden).
      options.compile_only = options.assembly = true;
    } else if (argument == "-E") {
      options.preprocess_only = true;
    } else if (argument == "-dM") {
      options.dump_macros = true;
    } else if (argument == "-P" || argument == "-v") {
      // Both are cc1 spellings as well as public driver options. Meson uses
      // -P for header probes and -v to discover the target include search.
      options.frontend_options.push_back(argument);
    } else if (argument == "-MD" || argument == "-MMD") {
      options.dependency_output = true;
      options.include_system_dependencies = argument == "-MD";
    } else if (argument == "-MP") {
      options.phony_dependencies = true;
    } else if (argument == "-MF") {
      if (!take_option_value(argc, argv, index, "-MF",
                             options.dependency_file)) return -1;
    } else if (argument == "-MQ" || argument == "-MT") {
      if (!take_option_value(argc, argv, index, argument.c_str(),
                             options.dependency_target)) return -1;
    } else if (argument == "-shared") {
      options.shared_library = true;
    } else if (argument == "--dolly-kernel-plugin") {
      options.kernel_plugin = true;
    } else if (argument == "--dolly-kernel") {
      options.kernel = true;
    } else if (argument == "--dolly-cast-emulation") {
      options.cast_emulation = true;
    } else if (argument == "-rdynamic") {
      options.export_dynamic = true;
    } else if (argument == "-static") {
      // A program links its archives already (-Bstatic): dlopen (dso@0) is the one
      // way code joins it at run time. Makefiles pass it.
    } else if (argument == "-o") {
      if (!take_option_value(argc, argv, index, "-o", options.output)) return -1;
    } else if (starts_with(argument, "-o") && argument.size() > 2) {
      options.output = argument.substr(2);
    } else if (argument == "-x") {
      if (!take_option_value(argc, argv, index, "-x", options.forced_language)) return -1;
      if (!is_language(options.forced_language)) {
        std::fprintf(stderr, "%s: unsupported language: %s\n",
                     argv[0], options.forced_language.c_str());
        return -1;
      }
    } else if (starts_with(argument, "-x") && argument.size() > 2) {
      options.forced_language = argument.substr(2);
      if (!is_language(options.forced_language)) {
        std::fprintf(stderr, "%s: unsupported language: %s\n",
                     argv[0], options.forced_language.c_str());
        return -1;
      }
    } else if (starts_with(argument, "-std=")) {
      options.standard_selected = true;
      options.frontend_options.push_back(argument);
    } else if (argument == "-O0" || argument == "-O1" ||
               argument == "-O2" || argument == "-O3" ||
               argument == "-Os" || argument == "-Oz") {
      options.optimization_selected = true;
      options.frontend_options.push_back(argument);
    } else if (argument == "-funsigned-char" || argument == "-fno-signed-char") {
      options.unsigned_char = true;
    } else if (argument == "-fsigned-char" || argument == "-fno-unsigned-char") {
      options.unsigned_char = false;
    } else if (argument == "-fexceptions" || argument == "-fcxx-exceptions") {
      // Accept Clang's public positive spellings. Process-target C++ enables
      // both frontend exception modes below; recording the option here keeps
      // the usual last-option-wins driver behavior when build systems probe
      // or state the default explicitly.
      options.exceptions_disabled = false;
    } else if (argument == "-fno-exceptions") {
      // Emscripten's ordinary default is -fignore-exceptions. Bootstrap
      // libraries and build tools can opt into the smaller, explicit
      // no-exception target profile used by Dolly version 0.
      options.exceptions_disabled = true;
    } else if (argument == "-fno-rtti") {
      options.frontend_options.push_back("-fno-rtti");
    } else if (argument == "-fpermissive") {
      // GCC accepts this for downgraded C++ diagnostics; Clang deliberately
      // accepts and ignores it. Mirror that compatibility at Dolly's driver
      // boundary rather than forwarding an ignored driver-only flag to cc1.
    } else if (argument == "-fno-builtin") {
      // Some embedded LLVM library-call lowerings omit WebAssembly symbol
      // signatures. Callers may retain ordinary typed libc calls instead.
      options.frontend_options.push_back(argument);
    } else if (argument == "-fno-strict-aliasing") {
      // This public Clang driver spelling maps to the cc1 option below. Some
      // upstream sources use representation-compatible typed views and need
      // Clang's relaxed type-based alias analysis.
      options.frontend_options.push_back("-relaxed-aliasing");
    } else if (argument == "-fno-strict-overflow" || argument == "-fwrapv") {
      // CPython's public build flags request two's-complement wrapping. Clang's
      // cc1 spelling is -fwrapv; the driver-level -fno-strict-overflow alias
      // is not accepted by CompilerInvocation directly.
      options.frontend_options.push_back("-fwrapv");
    } else if (argument == "-m64") {
      // Dolly has one fixed wasm64 target; Clang accepts the flag for it.
    } else if (argument == "-pthread") {
      options.pthread = true;
    } else if (argument == "-mthread-model") {
      std::string value;
      if (!take_option_value(argc, argv, index, "-mthread-model", value)) return -1;
      options.thread_model = value;
    } else if (argument == "-msimd128") {
      // Wasm SIMD, as Clang's driver spells it for this target; every browser
      // with memory64 has it. <wasm_simd128.h> and Emscripten's SSE compat
      // headers need the feature on the unit.
      options.frontend_options.push_back("-target-feature");
      options.frontend_options.push_back("+simd128");
    } else if (argument == "-fno-math-errno") {
      // Clang's WebAssembly driver compiles without math errno by default,
      // so the flag states the default and cc1 gets nothing.
    } else if (argument == "-fomit-frame-pointer" || argument == "-fno-omit-frame-pointer") {
      // cc1 already gets -mframe-pointer=none: WebAssembly has no frame pointer
      // to omit or keep, since the engine walks its own stack.
    } else if (argument == "-fuse-ld=lld") {
      // cc links with lld already, the one linker it has.
    } else if (starts_with(argument, "-ffp-contract=")) {
      options.floating_point.contract = argument.substr(std::strlen("-ffp-contract="));
    } else if (argument == "-ffast-math" || argument == "-fno-fast-math") {
      options.floating_point.fast(argument == "-ffast-math");
    } else if (argument == "-fno-signed-zeros" || argument == "-fsigned-zeros") {
      options.floating_point.signed_zeros = argument == "-fsigned-zeros";
    } else if (argument == "-freciprocal-math" || argument == "-fno-reciprocal-math") {
      options.floating_point.reciprocal = argument == "-freciprocal-math";
    } else if (argument == "-fassociative-math" || argument == "-fno-associative-math") {
      options.floating_point.associative = argument == "-fassociative-math";
    } else if (argument == "-ffinite-math-only" || argument == "-fno-finite-math-only") {
      options.floating_point.honor_infinities = options.floating_point.honor_nans =
          argument == "-fno-finite-math-only";
    } else if (argument == "-ftrapping-math" || argument == "-fno-trapping-math") {
      options.floating_point.trapping = argument == "-ftrapping-math";
      options.floating_point.exception_behavior = options.floating_point.trapping ? "strict" : "ignore";
    } else if (argument == "-flto" || argument == "-flto=full" || argument == "-flto=auto" ||
               argument == "-flto=jobserver") {
      // As Clang: the GCC spellings are full LTO. A unit compiles to bitcode,
      // which the link (wasm-ld's LTO) compiles with the rest.
      options.lto = "full";
    } else if (argument == "-flto=thin") {
      options.lto = "thin";
    } else if (argument == "-fno-lto") {
      options.lto.clear();
    } else if (argument == "-fstack-protector" || argument == "-fstack-protector-strong" ||
               argument == "-fstack-protector-all" || argument == "-fno-stack-protector") {
      // Canaries guard the buffers of the stack in linear memory; libc has
      // __stack_chk_guard and __stack_chk_fail.
      options.stack_protector = argument == "-fstack-protector" ? 1
          : argument == "-fstack-protector-strong" ? 2 : argument == "-fstack-protector-all" ? 3 : 0;
    } else if (argument == "-Qunused-arguments") {
      // cc warns about no unused argument.
    } else if (argument == "-fstandalone-debug") {
      // Clang's driver turns this into -debug-info-kind=standalone only with
      // -g, which is already the kind cc emits for -g; cc1 gets nothing here.
      options.limited_debug_info = false;
    } else if (argument == "-fno-standalone-debug") {
      // With -g, Clang's driver then emits -debug-info-kind=limited.
      options.limited_debug_info = true;
    } else if (starts_with(argument, "-ferror-limit=")) {
      // cc1 takes the limit as a separate argument.
      options.frontend_options.push_back("-ferror-limit");
      options.frontend_options.push_back(argument.substr(sizeof("-ferror-limit=") - 1));
    } else if (starts_with(argument, "-ftemplate-depth=")) {
      // SPIRV-Tools' CMake passes it to every Clang; cc1 takes it as it is.
      options.frontend_options.push_back(argument);
    } else if (argument == "-fPIC" || argument == "-fpic" || argument == "-fPIE" ||
               argument == "-fpie") {
      options.pic = true;
    } else if (argument == "-fno-pic" || argument == "-fno-PIC") {
      // Static code for a program's own link; it cannot go into a shared object.
      options.pic = false;
    } else if (argument == "-pipe") {
      // The compiler runs in one process.
    } else if (argument == "-fno-common") {
      // Clang's default; LLVM's CMake states it.
    } else if (argument == "-funroll-loops" || argument == "-fno-unroll-loops" ||
               argument == "-fignore-exceptions" ||
               starts_with(argument, "-fdebug-prefix-map=") ||
               starts_with(argument, "-fmacro-prefix-map=")) {
      // cc1 spells these as Clang's driver does.
      options.frontend_options.push_back(argument);
    } else if (starts_with(argument, "-ffile-prefix-map=")) {
      const std::string map = argument.substr(std::strlen("-ffile-prefix-map="));
      options.frontend_options.push_back("-fdebug-prefix-map=" + map);
      options.frontend_options.push_back("-fmacro-prefix-map=" + map);
    } else if (argument == "-nostdlib++") {
      // The link names its own C++ runtime; libc and the unwinder stay.
      options.no_standard_cxx_runtime = true;
    } else if (argument == "-funwind-tables" || argument == "-fno-unwind-tables" ||
               argument == "-fasynchronous-unwind-tables" ||
               argument == "-fno-asynchronous-unwind-tables") {
      // WebAssembly has no unwind tables: C++ exceptions use Wasm EH.
    } else if (argument == "-fexcess-precision=standard" || argument == "-fexcess-precision=fast") {
      // As Clang's driver for every target but x86: WebAssembly evaluates
      // each floating-point type at its own precision.
    } else if (argument == "-ffreestanding") {
      options.frontend_options.push_back(argument);
    } else if (argument == "-frounding-math" || argument == "-fno-rounding-math") {
      options.floating_point.rounding = argument == "-frounding-math";
    } else if (argument == "-nostdinc") {
      // No system header directory: musl's build names its own.
      options.no_standard_includes = true;
    } else if (argument == "-nostdinc++") {
      options.no_standard_cxx_includes = true;
    } else if (argument == "-ffunction-sections" || argument == "-fdata-sections") {
      options.frontend_options.push_back(argument);
    } else if (argument == "-Xclang") {
      std::string value;
      if (!take_option_value(argc, argv, index, "-Xclang", value)) return -1;
      options.frontend_options.push_back(value);
    } else if (argument == "-fdiagnostics-color=always") {
      options.frontend_options.push_back("-fcolor-diagnostics");
    } else if (argument == "-fdiagnostics-color=never") {
      options.frontend_options.push_back("-fno-color-diagnostics");
    } else if (argument == "-fdiagnostics-color=auto") {
      // Diagnostics are emitted through the active in-Wasm descriptor. Clang's
      // auto decision has no native terminal to query, so retain plain output.
    } else if (starts_with(argument, "-fvisibility=")) {
      options.frontend_options.push_back(argument);
    } else if (argument == "-fvisibility-inlines-hidden") {
      // C++ DSOs commonly hide inline definitions independently from the
      // default symbol visibility. This is a real Clang frontend option (and
      // is emitted by Meson for NumPy), so preserve it rather than treating it
      // as an unknown driver-only spelling.
      options.frontend_options.push_back(argument);
    } else if (argument == "-g" || argument == "-g2" || argument == "-g3") {
      // The embedded frontend is invoked as cc1, where the public driver
      // spelling `-g` is represented by explicit debug-info options.
      options.debug_info = DebugInfoKind::Full;
    } else if (argument == "-g1" || argument == "-gline-tables-only") {
      options.debug_info = DebugInfoKind::LineTables;
    } else if (argument == "-g0") {
      options.debug_info = DebugInfoKind::None;
    } else if (argument == "-s") {
      // As Clang's driver passes it, --strip-all: the name section goes too.
      options.strip_all = true;
    } else if (starts_with(argument, "-Wp,")) {
      // As GCC and Clang: each comma-separated ARG goes to the preprocessor,
      // cc1 here. Zig asks `cc -E -Wp,-v` for the libc's include directories.
      for (size_t begin = 4; begin < argument.size();) {
        const size_t end = std::min(argument.find(',', begin), argument.size());
        if (end > begin) options.frontend_options.push_back(argument.substr(begin, end - begin));
        begin = end + 1;
      }
    } else if (argument == "-pedantic" ||
               argument == "-pedantic-errors" ||
               argument == "-w" ||
               (starts_with(argument, "-W") &&
                !starts_with(argument, "-Wl,"))) {
      options.frontend_options.push_back(argument);
    } else if (argument == "-I" || argument == "-D" ||
               argument == "-U" || argument == "-include" ||
               argument == "-isystem" || argument == "-idirafter") {
      std::string value;
      if (!take_option_value(argc, argv, index, argument.c_str(), value)) return -1;
      options.frontend_options.push_back(argument);
      options.frontend_options.push_back(value);
    } else if ((starts_with(argument, "-idirafter") && argument.size() > 10) ||
               (starts_with(argument, "-isystem") && argument.size() > 8)) {
      options.frontend_options.push_back(argument);
    } else if ((starts_with(argument, "-I") || starts_with(argument, "-D") ||
                starts_with(argument, "-U")) && argument.size() > 2) {
      options.frontend_options.push_back(argument);
    } else if (argument == "-L" || argument == "-l") {
      std::string value;
      if (!take_option_value(argc, argv, index, argument.c_str(), value)) return -1;
      if (argument == "-L") options.inputs.push_back(argument + value);
      else add_library(options, value, options.inputs);
    } else if ((starts_with(argument, "-L") || starts_with(argument, "-l")) &&
               argument.size() > 2) {
      if (starts_with(argument, "-l")) add_library(options, argument.substr(2), options.inputs);
      else options.inputs.push_back(argument);
    } else if (starts_with(argument, "-Wl,")) {
      std::vector<std::string> values;
      for (size_t begin = 4; begin <= argument.size();) {
        const size_t end = std::min(argument.find(',', begin), argument.size());
        values.push_back(argument.substr(begin, end - begin));
        begin = end + 1;
      }
      add_linker_arguments(options, values);
    } else if (argument == "-Xlinker") {
      // As Clang's -Xlinker ARG: one linker argument, a comma kept. An option
      // and its value come as consecutive -Xlinker (-Xlinker -h -Xlinker NAME).
      std::vector<std::string> values;
      do {
        std::string value;
        if (!take_option_value(argc, argv, index, "-Xlinker", value)) return -1;
        values.push_back(value);
      } while (index + 1 < argc && std::strcmp(argv[index + 1], "-Xlinker") == 0 && ++index);
      add_linker_arguments(options, values);
    } else if (argument == "-") {
      options.inputs.push_back(argument);
    } else if (!argument.empty() && argument[0] == '-') {
      std::fprintf(stderr, "%s: unsupported option: %s\n",
                   argv[0], argument.c_str());
      return -1;
    } else {
      options.inputs.push_back(argument);
    }
  }
  if (options.pthread && options.thread_model == "single") {
    std::fprintf(stderr, "%s: -pthread is not allowed with -mthread-model single\n",
                 argv[0]);
    return -1;
  }
  return 0;
}

std::string error_text(llvm::Error error) {
  std::string text;
  llvm::raw_string_ostream stream(text);
  llvm::logAllUnhandledErrors(std::move(error), stream);
  stream.flush();
  return text;
}

std::vector<const char *> argument_pointers(
    const std::vector<std::string> &arguments) {
  std::vector<const char *> pointers;
  pointers.reserve(arguments.size());
  for (const std::string &argument : arguments) {
    pointers.push_back(argument.c_str());
  }
  return pointers;
}

// Clang compiles, and ar reads the symbols of LTO bitcode members.
void initialize_targets() {
  static bool targets_initialized = false;
  if (!targets_initialized) {
    llvm::InitializeAllTargets();
    llvm::InitializeAllTargetMCs();
    llvm::InitializeAllAsmPrinters();
    llvm::InitializeAllAsmParsers();
    targets_initialized = true;
  }
}

// As Clang's driver renders them (RenderFloatingPointOptions).
void render_floating_point(const FloatingPoint &fp, std::vector<std::string> &arguments) {
  const bool finite = !fp.honor_infinities && !fp.honor_nans;
  if (!fp.honor_infinities) arguments.push_back("-menable-no-infs");
  if (!fp.honor_nans) arguments.push_back("-menable-no-nans");
  if (fp.approximate_functions) arguments.push_back("-fapprox-func");
  if (fp.associative && fp.reciprocal && !fp.signed_zeros && fp.approximate_functions && !fp.trapping) {
    arguments.push_back("-funsafe-math-optimizations");
  }
  if (!fp.signed_zeros) arguments.push_back("-fno-signed-zeros");
  if (fp.associative && !fp.signed_zeros && !fp.trapping) arguments.push_back("-mreassociate");
  if (fp.reciprocal) arguments.push_back("-freciprocal-math");
  if (!fp.contract.empty()) arguments.push_back("-ffp-contract=" + fp.contract);
  if (fp.rounding) arguments.push_back("-frounding-math");
  if (!fp.exception_behavior.empty()) arguments.push_back("-ffp-exception-behavior=" + fp.exception_behavior);
  if (finite && fp.associative && fp.approximate_functions && fp.reciprocal && !fp.signed_zeros &&
      !fp.trapping) {
    arguments.push_back("-ffast-math");
  }
  if (finite) arguments.push_back("-ffinite-math-only");
  if (fp.basic_complex_range) arguments.push_back("-complex-range=basic");
}

// LLVM's object writers patch each relocation into the file they wrote with
// pwrite, which a file stream makes three kernel calls (lseek, write, lseek):
// over a hundred thousand for a large unit. Clang writes its outputs here into
// memory, as it does for a stream that cannot seek, and each file in one write.
class MemoryOutputFile final
    : public llvm::RTTIExtends<MemoryOutputFile, llvm::vfs::OutputFileImpl> {
 public:
  static char ID;
  explicit MemoryOutputFile(llvm::vfs::OutputFile file) : file(std::move(file)) {}
  llvm::raw_pwrite_stream &getOS() override { return stream; }
  llvm::Error keep() override {
    file.getOS() << stream.str();
    return file.keep();
  }
  llvm::Error discard() override { return file.discard(); }

 private:
  llvm::vfs::OutputFile file;
  llvm::SmallVector<char, 0> bytes;
  llvm::raw_svector_ostream stream{bytes};
};
char MemoryOutputFile::ID = 0;

class MemoryOutputBackend final : public llvm::vfs::ProxyOutputBackend {
 public:
  MemoryOutputBackend()
      : ProxyOutputBackend(llvm::makeIntrusiveRefCnt<llvm::vfs::OnDiskOutputBackend>()) {}

 protected:
  llvm::IntrusiveRefCntPtr<llvm::vfs::OutputBackend> cloneImpl() const override {
    return llvm::makeIntrusiveRefCnt<MemoryOutputBackend>();
  }
  llvm::Expected<std::unique_ptr<llvm::vfs::OutputFileImpl>> createFileImpl(
      llvm::StringRef path, std::optional<llvm::vfs::OutputConfig> config) override {
    llvm::vfs::OutputFile file;
    if (llvm::Error error = getUnderlyingBackend().createFile(path, config).moveInto(file)) {
      return std::move(error);
    }
    return std::make_unique<MemoryOutputFile>(std::move(file));
  }
};

bool run_clang(const std::string &source, const std::string &language,
               const std::string &output,
               const DriverOptions &options) {
  initialize_targets();

  // Dolly is an OS of LLVM's triple (demos/llvm/llvm-dolly-os.patch): __dolly__
  // and __unix__, the WebAssembly C ABI's layouts.
  std::vector<std::string> arguments = {"-triple", kTriple};
  if (options.preprocess_only) {
    arguments.push_back("-E");
    if (options.dump_macros) arguments.push_back("-dM");
  } else if (!options.lto.empty()) {
    arguments.insert(arguments.end(), {"-emit-llvm-bc", "-flto=" + options.lto, "-flto-unit"});
  } else {
    arguments.push_back(options.assembly ? "-S" : "-emit-obj");
  }
  if (!options.preprocess_only) {
    arguments.insert(arguments.end(), {
        "-clear-ast-before-backend",
        "-disable-llvm-verifier",
        "-discard-value-names",
        "-mframe-pointer=none",
        "-ffp-contract=on",
        "-mconstructor-aliases",
    });
  }
  // -E sees the macros -c compiles with: the relocation model here, the
  // target features and the exception model below.
  if (options.pic) {
    arguments.insert(arguments.end(), {"-mrelocation-model", "pic", "-pic-level", "2"});
  } else {
    arguments.insert(arguments.end(), {"-mrelocation-model", "static"});
  }
  // Clang's driver names the unit; without it debug information says <stdin>.
  arguments.insert(arguments.end(), {"-main-file-name", llvm::sys::path::filename(source).str()});
  if (options.pthread) arguments.push_back("-pthread");
  if (!options.thread_model.empty()) {
    arguments.push_back("-mthread-model");
    arguments.push_back(options.thread_model);
  }
  arguments.insert(arguments.end(), {
      "-target-cpu", "generic",
      "-target-feature", "+mutable-globals",
      "-target-feature", "+atomics",
      "-target-feature", "+bulk-memory",
      "-target-feature", "+exception-handling",
      "-target-feature", "+multivalue",
      "-target-feature", "+reference-types",
      "-exception-model=wasm",
  });
  arguments.insert(arguments.end(), {
      "-resource-dir", "/usr/lib/clang/24",
  });
  // As Clang's driver does: reproducible __DATE__, __TIME__ and __TIMESTAMP__.
  if (const char *epoch = std::getenv("SOURCE_DATE_EPOCH")) {
    arguments.insert(arguments.end(), {"-source-date-epoch", epoch});
  }
  // A kernel plugin is the sole resident dynamic object: its assertions reach
  // the kernel's own reporter (dolly_assert_fail, kernel/dolly.c), not a
  // process's __assert_fail. It calls the kernel's libc, the processes' musl,
  // through the functions abi/dolly-kernel-plugin-0.wat lists, and compiles
  // against the headers programs do.
  if (options.kernel_plugin) {
    arguments.insert(arguments.end(), {"-D", "__assert_fail=dolly_assert_fail"});
  }
  // The search Clang's driver gives the target, and cc1 none of its own:
  // libc++'s headers for C++, Clang's, then the libc's.
  arguments.insert(arguments.end(), {"-isysroot", "/", "-nostdsysteminc", "-nobuiltininc"});
  if (!options.no_standard_includes) {
    if (language == "c++" && !options.no_standard_cxx_includes) {
      arguments.insert(arguments.end(), {"-internal-isystem", "/usr/include/c++/v1"});
    }
    arguments.insert(arguments.end(), {
        "-internal-isystem", "/usr/lib/clang/24/include",
        "-internal-isystem", "/usr/include",
    });
  }
  arguments.insert(arguments.end(), {
      options.kernel_plugin ? "-fvisibility=hidden" : "-fvisibility=default",
      "-fgnuc-version=4.2.1",
      "-vectorize-loops",
      "-vectorize-slp",
  });
  if (!options.preprocess_only) {
    // Clang's -mllvm parser mutates LLVM process-global state on every
    // CompilerInvocation. Dolly embeds many sequential compiler jobs, so parse
    // the fixed target profile exactly once and keep per-job invocations free
    // of process-global backend options.
    static bool backend_options_initialized = false;
    if (!backend_options_initialized) {
      const std::vector<const char *> backend_arguments = {
          "dolly-cc",
          "-combiner-global-alias-analysis=false",
          "-wasm-enable-sjlj",
          "-wasm-use-legacy-eh=0",
          "-wasm-enable-eh",
          "-disable-lsr",
      };
      llvm::cl::ParseCommandLineOptions(
          backend_arguments.size(), backend_arguments.data());
      backend_options_initialized = true;
    }
  }
  if (!options.optimization_selected) arguments.push_back("-O2");
  if (options.unsigned_char) arguments.push_back("-fno-signed-char");
  if (!options.standard_selected) {
    arguments.push_back(language == "c++" ? "-std=gnu++17" : "-std=gnu17");
  }
  if (language == "c++") {
    // Process-target C++ deliberately retains libc++'s normal visibility
    // annotations.  Header-defined implementation details are hidden and
    // therefore stay in each DSO, while its public, out-of-line ABI remains
    // unresolved for the single runtime provider owned by the executable.
    if (!options.exceptions_disabled) {
      arguments.push_back("-fcxx-exceptions");
      arguments.push_back("-fexceptions");
    }
  }
  if (!options.preprocess_only && options.debug_info != DebugInfoKind::None) {
    arguments.push_back(options.debug_info != DebugInfoKind::Full
                            ? "-debug-info-kind=line-tables-only"
                        : options.limited_debug_info ? "-debug-info-kind=limited"
                                                     : "-debug-info-kind=standalone");
    arguments.push_back("-dwarf-version=5");
  }
  render_floating_point(options.floating_point, arguments);
  if (options.stack_protector != 0) {
    arguments.insert(arguments.end(), {"-stack-protector", std::to_string(options.stack_protector)});
  }
  arguments.insert(arguments.end(), options.frontend_options.begin(),
                   options.frontend_options.end());
  if (!options.preprocess_only && options.dependency_output) {
    arguments.insert(arguments.end(), {
        "-dependency-file", dependency_file(options, source),
        "-MT", dependency_target(options, source),
    });
    if (options.include_system_dependencies) {
      arguments.push_back("-sys-header-deps");
    }
    if (options.phony_dependencies) arguments.push_back("-MP");
  }
  if (!output.empty()) arguments.insert(arguments.end(), {"-o", output});
  arguments.insert(arguments.end(), {"-x", language, source});
  const std::vector<const char *> pointers = argument_pointers(arguments);

  auto diagnostic_ids = clang::DiagnosticIDs::create();
  clang::DiagnosticOptions diagnostic_options;
  auto *diagnostic_buffer = new clang::TextDiagnosticBuffer;
  clang::DiagnosticsEngine parsing_diagnostics(
      diagnostic_ids, diagnostic_options, diagnostic_buffer);

  auto invocation = std::make_shared<clang::CompilerInvocation>();
  const bool parsed = clang::CompilerInvocation::CreateFromArgs(
      *invocation, pointers, parsing_diagnostics, "dolly-cc");

  auto pch = std::make_shared<clang::PCHContainerOperations>();
  pch->registerWriter(
      std::make_unique<clang::ObjectFilePCHContainerWriter>());
  pch->registerReader(
      std::make_unique<clang::ObjectFilePCHContainerReader>());
  clang::CompilerInstance compiler(std::move(invocation), std::move(pch));
  // LLVM's getRealFileSystem() is process-global. Dolly runs many independent
  // compiler jobs in one long-lived Wasm userspace, including jobs launched by
  // package build frontends. Give each synchronous job its own physical VFS so
  // frontend-local filesystem state cannot leak into the next invocation.
  auto physical_filesystem = llvm::IntrusiveRefCntPtr<llvm::vfs::FileSystem>(
      llvm::vfs::createPhysicalFileSystem());
  compiler.createVirtualFileSystem(std::move(physical_filesystem),
                                   diagnostic_buffer);
  compiler.setOutputManager(llvm::makeIntrusiveRefCnt<MemoryOutputBackend>());
  compiler.createDiagnostics();
  diagnostic_buffer->FlushDiagnostics(compiler.getDiagnostics());

  return parsed && clang::ExecuteCompilerInvocation(&compiler);
}

// Whether assembly text holds only line markers, comments and blank lines.
bool assembles_nothing(const std::string &path) {
  auto buffer = llvm::MemoryBuffer::getFile(path);
  if (!buffer) return false;
  for (llvm::StringRef rest = (*buffer)->getBuffer(); !rest.empty();) {
    auto [line, next] = rest.split('\n');
    line = line.trim();
    if (!line.empty() && !line.starts_with("#") && !line.starts_with("//")) return false;
    rest = next;
  }
  return true;
}

// Dolly has no WebAssembly assembler. Assembly that preprocesses to nothing,
// such as x86 code behind #if, still yields an empty object as with Clang;
// any real assembly fails explicitly.
bool run_frontend(const std::string &source, const std::string &language,
                  const std::string &output,
                  const DriverOptions &options) {
  if (options.preprocess_only ||
      (language != "assembler" && language != "assembler-with-cpp")) {
    return run_clang(source, language, output, options);
  }
  std::string text = source;
  if (language == "assembler-with-cpp") {
    DriverOptions preprocessing = options;
    preprocessing.preprocess_only = true;
    text = output + ".s";
    if (!run_clang(source, language, text, preprocessing)) return false;
  }
  const bool empty = assembles_nothing(text);
  if (text != source) std::remove(text.c_str());
  if (!empty) {
    std::fprintf(stderr, "dolly-cc: %s: WebAssembly assembly is unsupported\n",
                 source.c_str());
    return false;
  }
  const std::string blank = output + ".c";
  FILE *file = std::fopen(blank.c_str(), "w");
  if (file == nullptr) return false;
  std::fclose(file);
  DriverOptions compiling = options;
  compiling.dependency_output = false;
  const bool compiled = run_clang(blank, "c", output, compiling);
  std::remove(blank.c_str());
  return compiled;
}

bool link_side_module(const std::string &output,
                      const std::vector<std::string> &inputs,
                      bool bind_defined_locally, bool strip_debug) {
  std::vector<std::string> arguments = {
      "wasm-ld",
      "-o", output,
      "-Bdynamic",
      // Parallel section merging can assign equal-priority chunks in
      // scheduler order. Stable module-cache snapshots require fixed bytes.
      "--threads=1",
      "--shared-memory",
      "--no-check-features",
      "--export=__wasm_call_ctors",
      "--unresolved-symbols=import-dynamic",
      "-shared",
      "--stack-first",
      "--extra-features=extended-const",
      "--export-dynamic",
  };
  if (strip_debug) arguments.push_back("--strip-debug");
  // Keep header-defined C++ implementations local to the resident plugin.
  // It has no separate C++ runtime; all remaining imports must fit the ABI.
  if (bind_defined_locally) arguments.push_back("-Bsymbolic");
  arguments.insert(arguments.end(), inputs.begin(), inputs.end());
  arguments.push_back("-L/usr/lib");
  arguments.insert(arguments.end(), {
      "-mwasm64",
  });
  const std::vector<const char *> pointers = argument_pointers(arguments);
  const lld::DriverDef driver = {lld::Flavor::Wasm, &lld::wasm::link};
  const lld::Result result =
      lld::lldMain(pointers, llvm::outs(), llvm::errs(), {driver});
  return result.retCode == 0 && result.canRunAgain;
}

// Every host module's client archive in the process sysroot. The linker pulls
// only referenced members, so a program records only the modules it uses.
std::vector<std::string> host_client_libraries() {
  std::vector<std::string> libraries;
  DIR *directory = opendir(kProcessSysroot);
  while (dirent *entry = directory == nullptr ? nullptr : readdir(directory)) {
    const std::string name = entry->d_name;
    if (name.size() > 11 && name.rfind("libdolly-", 0) == 0 &&
        name.compare(name.size() - 2, 2, ".a") == 0) {
      libraries.push_back("-l" + name.substr(3, name.size() - 5));
    }
  }
  if (directory != nullptr) closedir(directory);
  std::sort(libraries.begin(), libraries.end());
  return libraries;
}

// The symbols a file of the process sysroot lists, one a line (libc.symbols,
// and the host modules' exports, scripts/build.sh); a file that lists none is
// an error.
bool read_symbols(const std::string &path, std::vector<std::string> &symbols) {
  auto buffer = llvm::MemoryBuffer::getFile(path, false, false);
  if (!buffer) {
    std::fprintf(stderr, "dolly-cc: cannot read %s: %s\n", path.c_str(),
                 buffer.getError().message().c_str());
    return false;
  }
  const size_t before = symbols.size();
  for (llvm::StringRef rest = buffer.get()->getBuffer(); !rest.empty();) {
    auto [line, remainder] = rest.split('\n');
    rest = remainder;
    line = line.trim();
    if (!line.empty()) symbols.push_back(line.str());
  }
  if (symbols.size() == before) {
    std::fprintf(stderr, "dolly-cc: %s lists no symbol\n", path.c_str());
    return false;
  }
  return true;
}

// The names an archive's symbol table lists, or none when it is not there yet
// (system-build links C programs before it builds the C++ runtime).
bool archive_symbols(const std::string &path, std::vector<std::string> &symbols) {
  auto buffer = llvm::MemoryBuffer::getFile(path, false, false);
  if (!buffer) return buffer.getError() == std::errc::no_such_file_or_directory;
  auto archive = llvm::object::Archive::create(buffer.get()->getMemBufferRef());
  if (!archive) {
    std::fprintf(stderr, "dolly-cc: %s: %s\n", path.c_str(), error_text(archive.takeError()).c_str());
    return false;
  }
  for (const llvm::object::Archive::Symbol &symbol : (*archive)->symbols()) {
    symbols.push_back(symbol.getName().str());
  }
  return true;
}

std::string process_library(const char *name) {
  return std::string(kProcessSysroot) + "/" + name;
}

uint64_t process_maximum_memory_pages();

// Dolly's kernel (Dollyfile-kernel): its memory imported and shared, a 16 MiB stack below its
// data, its table exported and growable for the resident plugin, no entry (_initialize starts it).
// The recipe gives its exports and memory limits (-Wl); the processes' libc and builtins come last,
// whose process layer the kernel's own system calls keep out (kernel/fs.c, kernel/sys.c).
bool link_kernel(const std::string &output, const std::vector<std::string> &inputs, bool strip_debug) {
  std::vector<std::string> arguments = {
      "wasm-ld", "-o", output, "-Bstatic", "--threads=1", "--no-entry",
      "--import-memory", "--shared-memory", "--export-table", "--growable-table",
      "--export=__stack_pointer", "--stack-first", "-z", "stack-size=16777216",
      "--no-check-features",
  };
  if (strip_debug) arguments.push_back("--strip-debug");
  arguments.insert(arguments.end(), inputs.begin(), inputs.end());
  arguments.insert(arguments.end(), {"-L/usr/lib", process_library("libc.a"), kBuiltins, "-mwasm64"});
  const std::vector<const char *> pointers = argument_pointers(arguments);
  const lld::DriverDef driver = {lld::Flavor::Wasm, &lld::wasm::link};
  const lld::Result result =
      lld::lldMain(pointers, llvm::outs(), llvm::errs(), {driver});
  return result.retCode == 0 && result.canRunAgain;
}

// wasm-ld's option for the contract's maximum; empty, after a message, without it.
std::string maximum_memory_option() {
  const uint64_t pages = process_maximum_memory_pages();
  return pages == 0 ? "" : "--max-memory=" + std::to_string(pages * kWasmPageBytes);
}

bool link_process_executable(const std::string &output,
                             const std::vector<std::string> &inputs,
                             bool needs_cxx_runtime,
                             bool export_dynamic,
                             bool strip_debug, bool pthread) {
  const std::string maximum_memory = maximum_memory_option();
  if (maximum_memory.empty()) return false;
  std::vector<std::string> arguments = {
      "wasm-ld",
      "-o", output,
      "-Bstatic",
      "--threads=1",
      "--import-memory",
      "--shared-memory",
      "--export=__stack_pointer",
      "--export-table",
      "--growable-table",
      // Match the conventional Linux soft stack limit. Real build systems and
      // language runtimes routinely place buffers larger than WASI's tiny
      // historical 64 KiB default on the stack.
      "-z", "stack-size=8388608",
      maximum_memory,
      // At least 16 MiB, which a DSO's memory import expects, and room for
      // the program's data: an 8 MiB heap above its data and stack.
      "--initial-heap=8388608",
      "--no-stack-first",
      "--table-base=1",
      "--global-base=1024",
      "--extra-features=extended-const",
  };
  arguments.push_back(export_dynamic ? "--export-dynamic"
                                     : "--no-export-dynamic");
  if (strip_debug) arguments.push_back("--strip-debug");
  // What the host modules export from a program built with -pthread or
  // -rdynamic (their manifests' ccExports): threads@0's entry, and dso@0's
  // allocator, which selects its client from libdolly-dso.a (without it dlopen
  // is libc's refusal).
  std::vector<std::string> exports;
  if (pthread && !read_symbols(process_library("pthread.exports"), exports)) return false;
  if (export_dynamic && !read_symbols(process_library("rdynamic.exports"), exports)) return false;
  for (const std::string &symbol : exports) arguments.push_back("--export=" + symbol);
  // A process that hosts modules owns the one libc, C++ runtime and runtime@0
  // client of its address space, and exports them whole, even when it is C
  // (CPython is): a module's calls into them are its imports
  // (link_process_shared_object).
  const std::vector<std::string> cxx_runtime = {
      process_library("libc++.a"), process_library("libc++abi.a"), process_library("libunwind.a")};
  std::vector<std::string> provided;
  if (export_dynamic) {
    if (!read_symbols(kLibcSymbols, provided)) return false;
    for (const std::string &archive : cxx_runtime) {
      if (!archive_symbols(archive, provided)) return false;
    }
    if (!archive_symbols(process_library("libdolly-runtime.a"), provided)) return false;
  }
  for (const std::string &symbol : provided) arguments.push_back("--export-if-defined=" + symbol);
  // crt1.o first, as Clang links it: the function whose address it takes
  // (__main_void) is the table's first entry, 1, so that no signal handler
  // is SIG_IGN's 1.
  arguments.push_back(process_library("crt1.o"));
  arguments.insert(arguments.end(), inputs.begin(), inputs.end());
  // The default directories after the command line's -L: wasm-ld searches
  // them in the order given, and the user's come first, as in Clang and c99.
  arguments.insert(arguments.end(), {"-L/usr/lib", "-L" + std::string(kProcessSysroot)});
  const std::vector<std::string> clients = host_client_libraries();
  arguments.insert(arguments.end(), clients.begin(), clients.end());
  // A threaded program: threads@0's client, and mimalloc's malloc ahead of
  // libc's (a heap per thread, where dlmalloc locks one).
  if (pthread) {
    arguments.insert(arguments.end(), {process_library("threads.o"), process_library("libmimalloc.a")});
  }
  arguments.push_back(process_library("libc.a"));
  if (needs_cxx_runtime || export_dynamic) {
    arguments.insert(arguments.end(), cxx_runtime.begin(), cxx_runtime.end() - 1);
  }
  // system-build builds the unwinder too. The C programs it links before that
  // unwind nothing.
  if (llvm::sys::fs::exists(cxx_runtime.back())) arguments.push_back(cxx_runtime.back());
  arguments.push_back(kBuiltins);
  arguments.insert(arguments.end(), {
      "-mwasm64",
      "-mllvm", "-combiner-global-alias-analysis=false",
      "-mllvm", "-wasm-enable-sjlj",
      "-mllvm", "-wasm-use-legacy-eh=0",
      "-mllvm", "-disable-lsr",
      "-mllvm", "-wasm-enable-eh",
  });
  const std::vector<const char *> pointers = argument_pointers(arguments);
  const lld::DriverDef driver = {lld::Flavor::Wasm, &lld::wasm::link};
  const lld::Result result =
      lld::lldMain(pointers, llvm::outs(), llvm::errs(), {driver});
  return result.retCode == 0 && result.canRunAgain;
}

// Binaryen's cast emulation: every indirect call of the program goes through
// one signature, 32 i64 parameters (GTK makes a call of 17), and every table
// entry through a thunk of it, so a call through a pointer cast to a function
// type of other parameters works.
bool emulate_casts(const std::string &path, bool strip_all) {
  const std::string emulated = path + ".emulated";
  std::vector<const char *> arguments = {"wasm-opt", "--fpcast-emu", "--pass-arg=max-func-params@32"};
  if (strip_all) arguments.insert(arguments.end(), {"--strip-debug", "--strip-producers", "--strip-target-features"});
  arguments.insert(arguments.end(), {path.c_str(), "-o", emulated.c_str(), nullptr});
  pid_t pid = 0;
  if (const int error = posix_spawnp(&pid, "wasm-opt", nullptr, nullptr, const_cast<char *const *>(arguments.data()), environ)) {
    std::fprintf(stderr, "dolly-cc: --dolly-cast-emulation runs wasm-opt, of the binaryen package: %s\n",
                 std::strerror(error));
    return false;
  }
  int status = 0;
  if (waitpid(pid, &status, 0) != pid || !WIFEXITED(status) || WEXITSTATUS(status) != 0) {
    std::fprintf(stderr, "dolly-cc: wasm-opt --fpcast-emu failed: %s\n", path.c_str());
    std::remove(emulated.c_str());
    return false;
  }
  return std::rename(emulated.c_str(), path.c_str()) == 0;
}

bool link_process_shared_object(const std::string &output,
                                const std::vector<std::string> &inputs,
                                bool strip_debug) {
  const std::string maximum_memory = maximum_memory_option();
  if (maximum_memory.empty()) return false;
  std::vector<std::string> arguments = {
      "wasm-ld",
      "-o", output,
      "-Bdynamic",
      "--threads=1",
      "--shared-memory",
      "--no-check-features",
      "--export=__wasm_call_ctors",
      "--export-dynamic",
      "--unresolved-symbols=import-dynamic",
      "-shared",
      // Dolly intentionally has no ELF-style symbol interposition. Bind a
      // DSO's own definitions locally so template instantiations and other
      // implementation details do not become imports from the executable.
      // Truly undefined libc, Python, and C++ ABI symbols remain imports.
      "-Bsymbolic",
      // The thread that loads a library uses the copy of its thread-locals
      // its start function initialises; in a -pthread host the loader gives
      // every other thread a block of __tls_size bytes for __wasm_init_tls.
      "--export-if-defined=__wasm_init_tls",
      "--export-if-defined=__tls_size",
      "--export-if-defined=__tls_align",
      "--stack-first",
      maximum_memory,
      "--extra-features=extended-const",
  };
  if (strip_debug) arguments.push_back("--strip-debug");
  arguments.insert(arguments.end(), inputs.begin(), inputs.end());
  arguments.insert(arguments.end(), {"-L" + std::string(kProcessSysroot), "-L/usr/lib"});
  // Compiler builtins are implementation details of the DSO. libc, libc++,
  // libc++abi, the allocator, and Dolly runtime symbols deliberately remain
  // dynamic imports resolved from the owning -rdynamic process.  There must
  // be exactly one instance of their mutable runtime state per process.
  arguments.push_back(kBuiltins);
  arguments.insert(arguments.end(), {
      "-mwasm64",
      "-mllvm", "-combiner-global-alias-analysis=false",
      "-mllvm", "-wasm-enable-sjlj",
      "-mllvm", "-wasm-use-legacy-eh=0",
      "-mllvm", "-disable-lsr",
      "-mllvm", "-wasm-enable-eh",
  });
  const std::vector<const char *> pointers = argument_pointers(arguments);
  const lld::DriverDef driver = {lld::Flavor::Wasm, &lld::wasm::link};
  const lld::Result result =
      lld::lldMain(pointers, llvm::outs(), llvm::errs(), {driver});
  return result.retCode == 0 && result.canRunAgain;
}

bool load_wasm(const std::string &path, LoadedWasm &loaded) {
  auto bytes = llvm::MemoryBuffer::getFile(path, false, false);
  if (!bytes) {
    std::fprintf(stderr, "dolly-cc: could not read %s: %s\n",
                 path.c_str(), bytes.getError().message().c_str());
    return false;
  }
  llvm::Error error = llvm::Error::success();
  auto object = std::make_unique<llvm::object::WasmObjectFile>(
      bytes.get()->getMemBufferRef(), error);
  if (error) {
    const std::string message = error_text(std::move(error));
    std::fprintf(stderr, "dolly-cc: invalid Wasm file %s: %s\n",
                 path.c_str(), message.c_str());
    return false;
  }
  loaded.bytes = std::move(bytes.get());
  loaded.object = std::move(object);
  return true;
}

std::string interface_key(llvm::StringRef module, llvm::StringRef field) {
  return module.str() + "\n" + field.str();
}

// A function or tag type whose value types LLVM models completely.
const llvm::wasm::WasmSignature *callable_type(const LoadedWasm &loaded,
                                               uint32_t index) {
  const llvm::ArrayRef<llvm::wasm::WasmSignature> types = loaded.object->types();
  if (index >= types.size() ||
      types[index].Kind == llvm::wasm::WasmSignature::Placeholder) {
    return nullptr;
  }
  const auto modeled = [](llvm::wasm::ValType type) {
    return type != llvm::wasm::ValType::OTHERREF;
  };
  return llvm::all_of(types[index].Params, modeled) &&
                 llvm::all_of(types[index].Returns, modeled)
             ? &types[index]
             : nullptr;
}

bool same_callable_type(const llvm::wasm::WasmSignature *left,
                        const llvm::wasm::WasmSignature *right) {
  return left != nullptr && right != nullptr && left->Params == right->Params &&
         left->Returns == right->Returns;
}

const char *wat_value_type(llvm::wasm::ValType type) {
  switch (type) {
    case llvm::wasm::ValType::I32: return "i32";
    case llvm::wasm::ValType::I64: return "i64";
    case llvm::wasm::ValType::F32: return "f32";
    case llvm::wasm::ValType::F64: return "f64";
    case llvm::wasm::ValType::V128: return "v128";
    case llvm::wasm::ValType::FUNCREF: return "funcref";
    case llvm::wasm::ValType::EXTERNREF: return "externref";
    case llvm::wasm::ValType::EXNREF: return "exnref";
    default: return "unknown";
  }
}

void print_value_types(const char *label,
                       llvm::ArrayRef<llvm::wasm::ValType> types) {
  if (types.empty()) return;
  std::fprintf(stderr, " (%s", label);
  for (llvm::wasm::ValType type : types) std::fprintf(stderr, " %s", wat_value_type(type));
  std::fputc(')', stderr);
}

void print_import_signature(const LoadedWasm &loaded,
                            const llvm::wasm::WasmImport &entry) {
  const llvm::wasm::WasmSignature *signature =
      callable_type(loaded, entry.SigIndex);
  if (entry.Kind != llvm::wasm::WASM_EXTERNAL_FUNCTION || signature == nullptr) {
    return;
  }
  std::fprintf(stderr, "  (import \"%s\" \"%s\" (func",
               entry.Module.str().c_str(), entry.Field.str().c_str());
  print_value_types("param", signature->Params);
  print_value_types("result", signature->Returns);
  std::fputs("))\n", stderr);
}

bool provider_limits_satisfy(const llvm::wasm::WasmLimits &provider,
                             const llvm::wasm::WasmLimits &required,
                             bool dynamic_minimum) {
  constexpr uint8_t shape_flags = llvm::wasm::WASM_LIMITS_FLAG_IS_SHARED |
                                  llvm::wasm::WASM_LIMITS_FLAG_IS_64;
  if ((provider.Flags & shape_flags) != (required.Flags & shape_flags)) return false;
  if (!dynamic_minimum && provider.Minimum < required.Minimum) return false;
  const bool required_has_max =
      (required.Flags & llvm::wasm::WASM_LIMITS_FLAG_HAS_MAX) != 0;
  const bool provider_has_max =
      (provider.Flags & llvm::wasm::WASM_LIMITS_FLAG_HAS_MAX) != 0;
  if (required_has_max &&
      (!provider_has_max || provider.Maximum > required.Maximum)) {
    return false;
  }
  return true;
}

bool provider_import_satisfies(
    const LoadedWasm &provider_object,
    const llvm::wasm::WasmImport &provider,
    const LoadedWasm &required_object,
    const llvm::wasm::WasmImport &required) {
  if (provider.Kind != required.Kind) return false;
  switch (provider.Kind) {
    case llvm::wasm::WASM_EXTERNAL_FUNCTION:
    case llvm::wasm::WASM_EXTERNAL_TAG:
      return same_callable_type(callable_type(provider_object, provider.SigIndex),
                                callable_type(required_object, required.SigIndex));
    case llvm::wasm::WASM_EXTERNAL_GLOBAL:
      return provider.Global == required.Global;
    case llvm::wasm::WASM_EXTERNAL_MEMORY:
      return provider_limits_satisfy(provider.Memory, required.Memory, false);
    case llvm::wasm::WASM_EXTERNAL_TABLE:
      return provider.Table.ElemType == required.Table.ElemType &&
             provider_limits_satisfy(provider.Table.Limits,
                                     required.Table.Limits, true);
    default:
      return false;
  }
}

const llvm::wasm::WasmSignature *function_signature(
    const LoadedWasm &loaded, uint32_t function_index) {
  uint32_t imported_index = 0;
  for (const llvm::wasm::WasmImport &entry : loaded.object->imports()) {
    if (entry.Kind != llvm::wasm::WASM_EXTERNAL_FUNCTION) continue;
    if (imported_index == function_index) return callable_type(loaded, entry.SigIndex);
    imported_index++;
  }
  for (const llvm::wasm::WasmFunction &function : loaded.object->functions()) {
    if (function.Index == function_index) {
      return callable_type(loaded, function.SigIndex);
    }
  }
  return nullptr;
}

bool is_mutable_i64_global(const llvm::wasm::WasmImport &entry) {
  return entry.Kind == llvm::wasm::WASM_EXTERNAL_GLOBAL &&
         entry.Global.Type == llvm::wasm::WASM_TYPE_I64 && entry.Global.Mutable;
}

bool validate_side_module_loaded(const std::string &path,
                                 const LoadedWasm &contract,
                                 const LoadedWasm &command) {
  auto first_section = command.object->section_begin();
  if (first_section == command.object->section_end()) {
    std::fprintf(stderr, "dolly-cc: %s has no sections\n", path.c_str());
    return false;
  }
  llvm::Expected<llvm::StringRef> first_name = first_section->getName();
  if (!first_name || *first_name != "dylink.0") {
    if (!first_name) llvm::consumeError(first_name.takeError());
    std::fprintf(stderr, "dolly-cc: %s does not begin with dylink.0\n",
                 path.c_str());
    return false;
  }

  std::map<std::string, const llvm::wasm::WasmImport *> allowed_imports;
  for (const llvm::wasm::WasmImport &entry : contract.object->imports()) {
    const std::string key = interface_key(entry.Module, entry.Field);
    if (!allowed_imports.emplace(key, &entry).second) {
      std::fprintf(stderr, "dolly-cc: duplicate contract import %s.%s\n",
                   entry.Module.str().c_str(), entry.Field.str().c_str());
      return false;
    }
  }

  bool has_memory = false;
  bool imports_valid = true;
  for (const llvm::wasm::WasmImport &entry : command.object->imports()) {
    const std::string key = interface_key(entry.Module, entry.Field);
    if (key == interface_key("env", "memory")) has_memory = true;
    const auto allowed = allowed_imports.find(key);
    if (allowed == allowed_imports.end()) {
      std::fprintf(stderr,
                   "dolly-cc: import is outside the kernel-plugin contract: %s.%s\n",
                   entry.Module.str().c_str(), entry.Field.str().c_str());
      print_import_signature(command, entry);
      imports_valid = false;
      continue;
    }
    if (!provider_import_satisfies(contract, *allowed->second,
                                   command, entry)) {
      std::fprintf(stderr, "dolly-cc: incompatible import: %s.%s\n",
                   entry.Module.str().c_str(), entry.Field.str().c_str());
      std::fputs("dolly-cc: contract requires\n", stderr);
      print_import_signature(contract, *allowed->second);
      std::fputs("dolly-cc: module imports\n", stderr);
      print_import_signature(command, entry);
      imports_valid = false;
    }
  }
  if (!imports_valid) return false;
  if (!has_memory) {
    std::fprintf(stderr, "dolly-cc: %s does not import env.memory\n", path.c_str());
    return false;
  }
  return true;
}

// The kernel plugin loader resolves imports only against the kernel's exports:
// a plugin has no needed libraries.
bool validate_kernel_plugin(const std::string &path) {
  LoadedWasm contract;
  LoadedWasm module;
  if (!load_wasm(kKernelContractPath, contract) || !load_wasm(path, module)) {
    return false;
  }
  if (!module.object->dylinkInfo().Needed.empty()) {
    std::fprintf(stderr, "dolly-cc: a kernel plugin cannot need libraries: %s\n",
                 path.c_str());
    return false;
  }
  return validate_side_module_loaded(path, contract, module);
}

bool process_section(const LoadedWasm &executable, llvm::StringRef name,
                     const unsigned char *expected, size_t expected_size,
                     size_t &matches) {
  matches = 0;
  for (const llvm::object::SectionRef &section : executable.object->sections()) {
    const llvm::object::WasmSection &wasm =
        executable.object->getWasmSection(section);
    if (wasm.Type != llvm::wasm::WASM_SEC_CUSTOM || wasm.Name != name) continue;
    ++matches;
    if (wasm.Content.size() != expected_size ||
        std::memcmp(wasm.Content.data(), expected, expected_size) != 0) {
      return false;
    }
  }
  return true;
}

void encode_u64_le(uint64_t value, unsigned char output[8]) {
  for (unsigned byte = 0; byte < 8; ++byte) {
    output[byte] = static_cast<unsigned char>(value >> (byte * 8));
  }
}

// MODULE's memory import, the one the process contract names.
const llvm::wasm::WasmImport *memory_import(const LoadedWasm &module) {
  for (const llvm::wasm::WasmImport &entry : module.object->imports()) {
    if (entry.Module == "env" && entry.Field == "memory" &&
        entry.Kind == llvm::wasm::WASM_EXTERNAL_MEMORY) return &entry;
  }
  return nullptr;
}

bool process_memory_requirements(const LoadedWasm &executable,
                                 unsigned char output[16]) {
  const llvm::wasm::WasmImport *memory = memory_import(executable);
  if (memory == nullptr) return false;
  encode_u64_le(memory->Memory.Minimum, output);
  encode_u64_le(memory->Memory.Maximum, output + 8);
  return true;
}

// The contract's maximum, in pages; 0, after a message, without it.
uint64_t process_maximum_memory_pages() {
  LoadedWasm contract;
  if (!load_wasm(kProcessContract, contract)) return 0;
  const llvm::wasm::WasmImport *memory = memory_import(contract);
  if (memory == nullptr) {
    std::fprintf(stderr, "dolly-cc: %s imports no memory\n", kProcessContract);
    return 0;
  }
  return memory->Memory.Maximum;
}

bool validate_process_executable(const std::string &path) {
  LoadedWasm executable;
  if (!load_wasm(path, executable)) return false;
  const uint64_t maximum_pages = process_maximum_memory_pages();
  if (maximum_pages == 0) return false;

  for (const llvm::object::SectionRef &section : executable.object->sections()) {
    const llvm::object::WasmSection &wasm =
        executable.object->getWasmSection(section);
    if (wasm.Type == llvm::wasm::WASM_SEC_CUSTOM && wasm.Name == "dylink.0") {
      std::fprintf(stderr, "dolly-cc: process executable %s is a side module\n",
                   path.c_str());
      return false;
    }
  }

  size_t import_count = 0;
  bool found_memory = false;
  bool found_call = false;
  for (const llvm::wasm::WasmImport &entry : executable.object->imports()) {
    ++import_count;
    if (entry.Module == "env" && entry.Field == "memory" &&
        entry.Kind == llvm::wasm::WASM_EXTERNAL_MEMORY) {
      constexpr uint8_t required_flags =
          llvm::wasm::WASM_LIMITS_FLAG_HAS_MAX |
          llvm::wasm::WASM_LIMITS_FLAG_IS_SHARED |
          llvm::wasm::WASM_LIMITS_FLAG_IS_64;
      if ((entry.Memory.Flags & required_flags) != required_flags ||
          entry.Memory.Minimum < 1 ||
          entry.Memory.Maximum > maximum_pages ||
          entry.Memory.Minimum > entry.Memory.Maximum) {
        std::fprintf(stderr,
                     "dolly-cc: process executable %s has incompatible memory64 limits\n",
                     path.c_str());
        return false;
      }
      found_memory = true;
      continue;
    }
    if (entry.Module == "dolly_process_0" && entry.Field == "call" &&
        entry.Kind == llvm::wasm::WASM_EXTERNAL_FUNCTION) {
      using llvm::wasm::ValType;
      const llvm::wasm::WasmSignature call(
          {ValType::I64},
          {ValType::I32, ValType::I64, ValType::I64, ValType::I64, ValType::I64});
      if (!same_callable_type(callable_type(executable, entry.SigIndex), &call)) {
        std::fprintf(stderr,
                     "dolly-cc: process executable %s has an incompatible call import\n",
                     path.c_str());
        return false;
      }
      found_call = true;
      continue;
    }
    std::fprintf(stderr, "dolly-cc: process import is outside dolly-process-0: %s.%s\n",
                 entry.Module.str().c_str(), entry.Field.str().c_str());
    print_import_signature(executable, entry);
    return false;
  }
  if (import_count != 2 || !found_memory || !found_call) {
    std::fprintf(stderr,
                 "dolly-cc: process executable %s does not import exactly memory and call\n",
                 path.c_str());
    return false;
  }

  const llvm::wasm::WasmExport *start = nullptr;
  for (const llvm::wasm::WasmExport &entry : executable.object->exports()) {
    if (entry.Name != "_start") continue;
    if (start != nullptr || entry.Kind != llvm::wasm::WASM_EXTERNAL_FUNCTION) {
      std::fprintf(stderr, "dolly-cc: process executable %s has an invalid _start\n",
                   path.c_str());
      return false;
    }
    start = &entry;
  }
  const llvm::wasm::WasmSignature no_arguments;
  if (start == nullptr ||
      !same_callable_type(function_signature(executable, start->Index),
                          &no_arguments)) {
    std::fprintf(stderr, "dolly-cc: process executable %s lacks _start()\n",
                 path.c_str());
    return false;
  }

  size_t digest_matches = 0, memory_matches = 0;
  unsigned char memory_requirements[16];
  if (!process_memory_requirements(executable, memory_requirements) ||
      !process_section(executable, "dolly.process", DOLLY_PROCESS_ABI_DIGEST,
                       sizeof(DOLLY_PROCESS_ABI_DIGEST), digest_matches) ||
      !process_section(executable, "dolly.process.memory", memory_requirements,
                       sizeof(memory_requirements), memory_matches) ||
      digest_matches != 0 || memory_matches != 0) {
    std::fprintf(stderr, "dolly-cc: process executable %s is already stamped\n",
                 path.c_str());
    return false;
  }
  return true;
}

bool validate_process_shared_object(const std::string &path) {
  LoadedWasm module;
  if (!load_wasm(path, module)) return false;
  const uint64_t maximum_pages = process_maximum_memory_pages();
  if (maximum_pages == 0) return false;
  auto first_section = module.object->section_begin();
  if (first_section == module.object->section_end()) return false;
  llvm::Expected<llvm::StringRef> first_name = first_section->getName();
  if (!first_name || *first_name != "dylink.0") {
    if (!first_name) llvm::consumeError(first_name.takeError());
    std::fprintf(stderr,
                 "dolly-cc: process shared object %s does not begin with dylink.0\n",
                 path.c_str());
    return false;
  }
  for (llvm::StringRef needed : module.object->dylinkInfo().Needed) {
    if (needed.empty() || needed.contains('/') || needed.contains("..")) {
      std::fprintf(stderr, "dolly-cc: invalid needed library name: %s\n",
                   needed.str().c_str());
      return false;
    }
  }

  bool found_memory = false;
  for (const llvm::wasm::WasmImport &entry : module.object->imports()) {
    if (entry.Module == "env" && entry.Field == "memory" &&
        entry.Kind == llvm::wasm::WASM_EXTERNAL_MEMORY) {
      constexpr uint8_t required_flags =
          llvm::wasm::WASM_LIMITS_FLAG_HAS_MAX |
          llvm::wasm::WASM_LIMITS_FLAG_IS_SHARED |
          llvm::wasm::WASM_LIMITS_FLAG_IS_64;
      if (found_memory || (entry.Memory.Flags & required_flags) != required_flags ||
          entry.Memory.Minimum > kProcessInitialMemoryPages ||
          entry.Memory.Maximum < maximum_pages) {
        std::fprintf(stderr,
                     "dolly-cc: process shared object %s has incompatible memory64\n",
                     path.c_str());
        return false;
      }
      found_memory = true;
      continue;
    }
    if (entry.Module == "env" &&
        (entry.Field == "__memory_base" || entry.Field == "__table_base")) {
      if (entry.Kind != llvm::wasm::WASM_EXTERNAL_GLOBAL ||
          entry.Global.Type != llvm::wasm::WASM_TYPE_I64 ||
          entry.Global.Mutable) return false;
      continue;
    }
    if (entry.Module == "env" && entry.Field == "__stack_pointer") {
      if (!is_mutable_i64_global(entry)) return false;
      continue;
    }
    if (entry.Module == "env" &&
        entry.Field == "__indirect_function_table") {
      if (entry.Kind != llvm::wasm::WASM_EXTERNAL_TABLE ||
          entry.Table.ElemType != llvm::wasm::ValType::FUNCREF ||
          (entry.Table.Limits.Flags & llvm::wasm::WASM_LIMITS_FLAG_IS_64) == 0) {
        return false;
      }
      continue;
    }
    // Ordinary process symbols live in the executable/DSO namespace. They are
    // not browser imports; the process-local loader resolves them by exact
    // WebAssembly type before instantiation.
    if (entry.Module == "env" &&
        (entry.Kind == llvm::wasm::WASM_EXTERNAL_FUNCTION ||
         entry.Kind == llvm::wasm::WASM_EXTERNAL_TAG)) {
      continue;
    }
    if ((entry.Module == "GOT.mem" || entry.Module == "GOT.func") &&
        is_mutable_i64_global(entry)) {
      continue;
    }
    std::fprintf(stderr,
                 "dolly-cc: process shared-object import is outside its namespace: %s.%s\n",
                 entry.Module.str().c_str(), entry.Field.str().c_str());
    return false;
  }
  if (!found_memory) {
    std::fprintf(stderr, "dolly-cc: process shared object %s does not import memory\n",
                 path.c_str());
    return false;
  }

  size_t dso_stamp_matches = 0, executable_stamp_matches = 0;
  if (!process_section(module, "dolly.process.dso", DOLLY_PROCESS_ABI_DIGEST,
                       sizeof(DOLLY_PROCESS_ABI_DIGEST), dso_stamp_matches) ||
      !process_section(module, "dolly.process", DOLLY_PROCESS_ABI_DIGEST,
                       sizeof(DOLLY_PROCESS_ABI_DIGEST), executable_stamp_matches) ||
      dso_stamp_matches != 0 || executable_stamp_matches != 0) {
    std::fprintf(stderr, "dolly-cc: process shared object %s is already stamped\n",
                 path.c_str());
    return false;
  }
  return true;
}

void append_uleb(std::vector<unsigned char> &bytes, uint64_t value) {
  do {
    unsigned char byte = static_cast<unsigned char>(value & 0x7f);
    value >>= 7;
    if (value != 0) byte |= 0x80;
    bytes.push_back(byte);
  } while (value != 0);
}

bool append_custom_section(const std::string &path, const char *name,
                           const unsigned char *data, size_t size) {
  const size_t name_size = std::strlen(name);
  std::vector<unsigned char> payload;
  append_uleb(payload, name_size);
  payload.insert(payload.end(), name, name + name_size);
  payload.insert(payload.end(), data, data + size);
  std::vector<unsigned char> section = {llvm::wasm::WASM_SEC_CUSTOM};
  append_uleb(section, payload.size());
  section.insert(section.end(), payload.begin(), payload.end());

  FILE *file = std::fopen(path.c_str(), "ab");
  if (file == nullptr) {
    std::fprintf(stderr, "dolly-cc: %s: %s\n", path.c_str(),
                 std::strerror(errno));
    return false;
  }
  bool ok = std::fwrite(section.data(), 1, section.size(), file) == section.size();
  if (std::fclose(file) != 0) ok = false;
  if (!ok) std::fprintf(stderr, "dolly-cc: could not stamp %s\n", path.c_str());
  return ok;
}

// A program and a module carry the libc's ABI as dolly.libc: the digest
// libc.abi holds in hex.
bool stamp_libc_abi(const std::string &output) {
  auto text = llvm::MemoryBuffer::getFile(kLibcAbi, false, false);
  std::string digest;
  if (!text || !llvm::tryGetFromHex(text.get()->getBuffer().trim(), digest) || digest.size() != 32) {
    std::fprintf(stderr, "dolly-cc: %s holds no SHA-256\n", kLibcAbi);
    return false;
  }
  return append_custom_section(output, "dolly.libc",
                               reinterpret_cast<const unsigned char *>(digest.data()), digest.size());
}

// The directories of the link's -rpath options (-Wl,-rpath,DIR or -rpath=DIR),
// joined by colons as DT_RUNPATH. wasm-ld writes them in a shared object's
// dylink.0 only, so a program keeps them as dolly.runpath, which the libc's
// dlopen searches.
std::string run_path(const DriverOptions &options) {
  std::string directories;
  const auto &linker = options.linker_options;
  for (size_t index = 0; index < linker.size(); ++index) {
    const std::string &text = linker[index].text;
    std::string directory;
    if ((text == "-rpath" || text == "--rpath") && index + 1 < linker.size()) {
      directory = linker[++index].text;
    } else if (starts_with(text, "-rpath=") || starts_with(text, "--rpath=")) {
      directory = text.substr(text.find('=') + 1);
    } else {
      continue;
    }
    if (!directories.empty()) directories += ':';
    directories += directory;
  }
  return directories;
}

bool stamp_process_executable(const std::string &output, const std::string &run_directories) {
  static_assert(sizeof(DOLLY_PROCESS_ABI_DIGEST) == 32);
  LoadedWasm executable;
  if (!load_wasm(output, executable)) return false;
  unsigned char memory_requirements[16];
  if (!process_memory_requirements(executable, memory_requirements)) return false;
  return append_custom_section(output, "dolly.process",
                               DOLLY_PROCESS_ABI_DIGEST,
                               sizeof(DOLLY_PROCESS_ABI_DIGEST)) &&
         append_custom_section(output, "dolly.process.memory",
                               memory_requirements,
                               sizeof(memory_requirements)) &&
         stamp_libc_abi(output) &&
         (run_directories.empty() ||
          append_custom_section(output, "dolly.runpath",
                                reinterpret_cast<const unsigned char *>(run_directories.data()),
                                run_directories.size()));
}

bool stamp_process_shared_object(const std::string &output) {
  static_assert(sizeof(DOLLY_PROCESS_ABI_DIGEST) == 32);
  return append_custom_section(output, "dolly.process.dso",
                               DOLLY_PROCESS_ABI_DIGEST,
                               sizeof(DOLLY_PROCESS_ABI_DIGEST)) &&
         stamp_libc_abi(output);
}

bool stamp_kernel_plugin(const std::string &output) {
  static_assert(sizeof(DOLLY_KERNEL_PLUGIN_ABI_DIGEST) == 32);
  return append_custom_section(output, "dolly.abi", DOLLY_KERNEL_PLUGIN_ABI_DIGEST,
                               sizeof(DOLLY_KERNEL_PLUGIN_ABI_DIGEST));
}

bool publish_file(const std::string &source, const std::string &output) {
  if (std::rename(source.c_str(), output.c_str()) == 0) return true;

  // WasmFS cannot rename across every backend boundary (notably /tmp into a
  // preloaded /usr directory). Build tools start dependents only after this
  // command exits, so they never observe this bounded publication fallback.
  FILE *input = std::fopen(source.c_str(), "rb");
  if (input == nullptr) {
    std::fprintf(stderr, "dolly-cc: could not open staged output: %s\n",
                 std::strerror(errno));
    return false;
  }
  std::remove(output.c_str());
  FILE *target = std::fopen(output.c_str(), "wb");
  if (target == nullptr) {
    std::fprintf(stderr, "dolly-cc: could not publish %s: %s\n",
                 output.c_str(), std::strerror(errno));
    std::fclose(input);
    return false;
  }

  unsigned char buffer[16384];
  bool ok = true;
  size_t count;
  while ((count = std::fread(buffer, 1, sizeof(buffer), input)) != 0) {
    if (std::fwrite(buffer, 1, count, target) != count) {
      ok = false;
      break;
    }
  }
  if (std::ferror(input)) ok = false;
  if (std::fclose(input) != 0) ok = false;
  if (std::fclose(target) != 0) ok = false;
  if (!ok) {
    std::fprintf(stderr, "dolly-cc: could not publish %s\n", output.c_str());
    std::remove(output.c_str());
  }
  return ok;
}

void cleanup(const std::vector<std::string> &paths) {
  for (const std::string &path : paths) std::remove(path.c_str());
}

std::string single_source_language(const DriverOptions &options,
                                  int default_language) {
  return options.inputs.size() == 1
             ? source_language(options.inputs[0], default_language,
                               options.forced_language)
             : "";
}

// Like Clang, -E stops after preprocessing whether or not -c is given too, as
// Meson gives it.
int preprocess(const DriverOptions &options, int default_language) {
  const std::string language = single_source_language(options, default_language);
  if (language.empty()) {
    std::fputs("dolly-cc: -E requires exactly one source input\n", stderr);
    return 64;
  }
  if (!run_frontend(options.inputs[0], language, options.output, options)) {
    std::fprintf(stderr, "dolly-cc: preprocessing failed: %s\n",
                 options.inputs[0].c_str());
    return 1;
  }
  return 0;
}

int compile_only(const DriverOptions &options, int default_language) {
  const std::string language = single_source_language(options, default_language);
  if (language.empty()) {
    std::fputs("dolly-cc: -c requires exactly one source input\n", stderr);
    return 64;
  }
  // Like Clang, the default object lands in the working directory.
  const std::string output = options.output.empty()
                                 ? input_stem(options.inputs[0]) + (options.assembly ? ".s" : ".o")
                                 : options.output;
  const std::string staged = temporary_path(output, 0, ".o");
  std::remove(staged.c_str());
  if (!run_frontend(options.inputs[0], language, staged, options)) {
    std::fprintf(stderr, "dolly-cc: compilation failed: %s\n",
                 options.inputs[0].c_str());
    std::remove(staged.c_str());
    return 1;
  }
  const bool published = publish_file(staged, output);
  std::remove(staged.c_str());
  return published ? 0 : 1;
}

int compile_and_link(const DriverOptions &options, int default_language) {
  if (options.pthread && options.kernel_plugin) {
    std::fputs("dolly-cc: -pthread builds processes, not kernel plugins\n", stderr);
    return 64;
  }
  if (options.kernel_plugin &&
      !options.shared_library) {
    std::fputs("dolly-cc: --dolly-kernel-plugin requires -shared\n", stderr);
    return 64;
  }
  if (options.kernel_plugin && options.link_cxx_runtime) {
    std::fputs("dolly-cc: the C++ runtime belongs to processes, not kernel plugins\n", stderr);
    return 64;
  }
  if (options.kernel && (options.kernel_plugin || options.shared_library || options.pthread ||
                         options.link_cxx_runtime)) {
    std::fputs("dolly-cc: --dolly-kernel links the kernel alone, in C\n", stderr);
    return 64;
  }
  const std::string output = options.output.empty() ? "a.out" : options.output;
  std::vector<std::string> temporary_objects;
  std::vector<std::string> link_inputs;
  bool needs_cxx_runtime = options.link_cxx_runtime ||
      (default_language == DOLLY_TOOLCHAIN_CXX && !options.no_standard_cxx_runtime);
  size_t placed = 0;
  const auto place_linker_options = [&](size_t inputs_before) {
    for (; placed < options.linker_options.size() &&
           options.linker_options[placed].inputs_before <= inputs_before; placed++) {
      link_inputs.push_back(options.linker_options[placed].text);
    }
  };
  for (size_t index = 0; index < options.inputs.size(); index++) {
    place_linker_options(index);
    const std::string &input = options.inputs[index];
    const std::string language = source_language(
        input, default_language, options.forced_language);
    if (language.empty()) {
      link_inputs.push_back(input);
      continue;
    }
    const std::string object = temporary_path(output, index, ".o");
    std::remove(object.c_str());
    if (language == "c++" && !options.no_standard_cxx_runtime) needs_cxx_runtime = true;
    if (!run_frontend(input, language, object, options)) {
      std::fprintf(stderr, "dolly-cc: compilation failed: %s\n", input.c_str());
      temporary_objects.push_back(object);
      cleanup(temporary_objects);
      return 1;
    }
    temporary_objects.push_back(object);
    link_inputs.push_back(object);
  }
  place_linker_options(options.inputs.size());
  // Cast emulation reads the program's features from the target_features
  // section, which --strip-all drops: wasm-opt strips after it instead.
  const bool emulated = options.cast_emulation && !options.kernel_plugin && !options.kernel;
  if (options.strip_all && !emulated) link_inputs.push_back("--strip-all");

  // Compiler-generated helpers are part of the target runtime, not Dolly's
  // platform substrate. A plugin links them so operations such as 128-bit
  // multiplication do not become kernel-plugin imports; processes get them
  // from their link profile.
  if (options.kernel_plugin) {
    link_inputs.push_back(kBuiltins);
  }

  const StagedLink staged(temporary_path(output, options.inputs.size() + 1, ""), output);
  const std::string &linked = staged.file;
  const bool linked_ok = options.kernel
      ? link_kernel(linked, link_inputs, options.debug_info == DebugInfoKind::None)
      : options.kernel_plugin
      ? link_side_module(linked, link_inputs,
                         needs_cxx_runtime,
                         options.debug_info == DebugInfoKind::None)
      : (options.shared_library
             ? link_process_shared_object(linked, link_inputs,
                                          options.debug_info == DebugInfoKind::None)
             : link_process_executable(linked, link_inputs,
                                       needs_cxx_runtime,
                                       options.export_dynamic,
                                       options.debug_info == DebugInfoKind::None, options.pthread));
  if (!linked_ok) {
    std::fprintf(stderr, "dolly-cc: link failed: %s\n", output.c_str());
    cleanup(temporary_objects);
    return 1;
  }
  cleanup(temporary_objects);
  if (emulated && !emulate_casts(linked, options.strip_all)) {
    return 1;
  }
  // The kernel's contracts are checked and stamped where it is used (scripts/dolly-abi.mjs).
  if (options.kernel) return publish_file(linked, output) ? 0 : 1;
  const bool valid = options.kernel_plugin
      ? validate_kernel_plugin(linked)
      : (options.shared_library
             ? validate_process_shared_object(linked)
             : validate_process_executable(linked));
  const bool stamped = valid && (options.kernel_plugin
      ? stamp_kernel_plugin(linked)
      : (options.shared_library ? stamp_process_shared_object(linked)
                                : stamp_process_executable(linked, run_path(options))));
  return stamped && publish_file(linked, output) ? 0 : 1;
}

int run_archive(int argc, const char *const *argv) {
  if (argc == 2 && std::strcmp(argv[1], "--help") == 0) {
    print_help(argv[0], DOLLY_TOOLCHAIN_AR);
    return 0;
  }
  if (argc == 2 && std::strcmp(argv[1], "--version") == 0) {
    std::puts("dolly ar: LLVM 24 deterministic GNU archives");
    return 0;
  }
  if (argc < 3) {
    print_help(argv[0], DOLLY_TOOLCHAIN_AR);
    return 64;
  }
  std::string operation = argv[1];
  if (!operation.empty() && operation[0] == '-') operation.erase(0, 1);
  // r replaces members of the same name, q appends, s alone rewrites the index.
  const bool replace = operation.find('r') != std::string::npos;
  const bool append = operation.find('q') != std::string::npos;
  if (operation.find_first_not_of("rqcsD") != std::string::npos || (replace && append) ||
      (!replace && !append && operation.find('s') == std::string::npos)) {
    std::fprintf(stderr,
                 "%s: only deterministic archive updates with r, q or s and [c][s][D] are supported\n",
                 argv[0]);
    return 64;
  }

  initialize_targets();
  std::vector<llvm::NewArchiveMember> members;
  auto archive_bytes = llvm::MemoryBuffer::getFile(argv[2], false, false);
  if (archive_bytes) {
    auto archive = llvm::object::Archive::create((*archive_bytes)->getMemBufferRef());
    if (!archive) {
      std::fprintf(stderr, "%s: %s: %s\n", argv[0], argv[2],
                   error_text(archive.takeError()).c_str());
      return 1;
    }
    if ((*archive)->isThin()) {
      std::fprintf(stderr, "%s: %s: thin archive updates are unsupported\n", argv[0], argv[2]);
      return 1;
    }
    llvm::Error error = llvm::Error::success();
    for (const auto &child : (*archive)->children(error)) {
      auto member = llvm::NewArchiveMember::getOldMember(child, true);
      if (!member) {
        error = member.takeError();
        break;
      }
      members.push_back(std::move(*member));
    }
    if (error) {
      std::fprintf(stderr, "%s: %s: %s\n", argv[0], argv[2],
                   error_text(std::move(error)).c_str());
      return 1;
    }
  } else if (archive_bytes.getError() != std::errc::no_such_file_or_directory || (!replace && !append)) {
    std::fprintf(stderr, "%s: %s: %s\n", argv[0], argv[2],
                 archive_bytes.getError().message().c_str());
    return 1;
  }
  std::vector<bool> replaced(members.size(), false);
  for (int index = 3; index < argc; index++) {
    llvm::Expected<llvm::NewArchiveMember> member =
        llvm::NewArchiveMember::getFile(argv[index], true);
    if (!member) {
      std::fprintf(stderr, "%s: %s: %s\n", argv[0], argv[index],
                   error_text(member.takeError()).c_str());
      return 1;
    }
    member->MemberName = llvm::sys::path::filename(member->MemberName);
    size_t existing = append ? replaced.size() : 0;
    while (existing < replaced.size() &&
           (replaced[existing] || members[existing].MemberName != member->MemberName)) ++existing;
    if (existing == replaced.size()) members.push_back(std::move(*member));
    else {
      members[existing] = std::move(*member);
      replaced[existing] = true;
    }
  }

  const std::string staged = temporary_path(argv[2], 0, ".a");
  std::remove(staged.c_str());
  llvm::Error error = llvm::writeArchive(
      staged, members, llvm::SymtabWritingMode::NormalSymtab,
      llvm::object::Archive::K_GNU, true, false);
  if (error) {
    std::fprintf(stderr, "%s: could not create %s: %s\n", argv[0], argv[2],
                 error_text(std::move(error)).c_str());
    std::remove(staged.c_str());
    return 1;
  }
  const bool published = publish_file(staged, argv[2]);
  std::remove(staged.c_str());
  return published ? 0 : 1;
}

} // namespace

extern "C" int dolly_toolchain_main(int argc, char **argv,
                                      int default_language) {
  if (argc < 1 || argv == nullptr || argv[0] == nullptr ||
      (default_language != DOLLY_TOOLCHAIN_C &&
       default_language != DOLLY_TOOLCHAIN_CXX &&
       default_language != DOLLY_TOOLCHAIN_LD &&
       default_language != DOLLY_TOOLCHAIN_AR)) {
    return 64;
  }
  llvm::BumpPtrAllocator response_allocator;
  llvm::StringSaver response_saver(response_allocator);
  llvm::SmallVector<const char *, 16> arguments(argv, argv + argc);
  if (!llvm::cl::ExpandResponseFiles(response_saver,
          llvm::cl::TokenizeGNUCommandLine, arguments) || arguments.size() > INT_MAX)
    return 64;
  argc = static_cast<int>(arguments.size());
  if (default_language == DOLLY_TOOLCHAIN_AR) {
    return run_archive(argc, arguments.data());
  }
  DriverOptions options;
  const int parse_status = parse_driver_options(argc, arguments.data(), options,
                                                default_language);
  if (parse_status > 0) return 0;
  if (parse_status < 0) return 64;
  if (options.linker_version && options.inputs.empty() &&
      !options.compile_only && !options.preprocess_only) {
    std::puts("LLD 24.0.0 (Dolly wasm-ld)");
    return 0;
  }
  if (options.print_search_dirs && options.inputs.empty() &&
      !options.compile_only && !options.preprocess_only) {
    // Match the conventional GCC/Clang query shape used by Meson and other
    // build frontends. These are target paths inside Dolly's shared kernel
    // filesystem; no browser or host path is exposed.
    std::puts("install: /usr/lib/clang/24");
    std::puts("programs: =/usr/bin");
    std::puts("libraries: =/usr/lib:/usr/lib/dolly/process");
    return 0;
  }
  if (options.dump_macros && !options.preprocess_only) {
    std::fprintf(stderr, "%s: -dM requires -E\n", argv[0]);
    return 64;
  }
  if (options.inputs.empty()) {
    std::fprintf(stderr, "%s: no input files\n", argv[0]);
    return 64;
  }
  if (default_language == DOLLY_TOOLCHAIN_LD) {
    if (options.compile_only || options.preprocess_only) {
      std::fprintf(stderr, "%s: compilation options are not accepted by ld\n",
                   argv[0]);
      return 64;
    }
    if (!options.forced_language.empty() || !options.frontend_options.empty()) {
      std::fprintf(stderr, "%s: compilation options are not accepted by ld\n",
                   argv[0]);
      return 64;
    }
    for (const std::string &input : options.inputs) {
      if (!source_language(input, DOLLY_TOOLCHAIN_C, "").empty()) {
        std::fprintf(stderr, "%s: ld does not compile source input: %s\n",
                     argv[0], input.c_str());
        return 64;
      }
    }
  }

  if (options.preprocess_only) {
    return preprocess(options, default_language);
  }
  return options.compile_only
             ? compile_only(options, default_language)
             : compile_and_link(options,
                                default_language == DOLLY_TOOLCHAIN_LD
                                    ? DOLLY_TOOLCHAIN_C
                                    : default_language);
}
