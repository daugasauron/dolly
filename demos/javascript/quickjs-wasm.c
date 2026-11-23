// WebAssembly for Janis: modules run in WAMR's fast interpreter, inside this
// process. dolly-node.js builds the WebAssembly namespace on the Dolly.wasm*
// functions here. A module and an instance live until the process ends.
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "quickjs.h"
#include "wasm_export.h"
// WAMR's own records, for the two things its embedding interface has no call
// for: binding a module's imported functions without a registry of names, and
// the type of the import a call came through.
#include "wasm_runtime.h"

// The interpreter's frames of one instance: Wasm calls do not use the native stack.
enum { WASM_STACK_BYTES = 8 * 1024 * 1024 };

typedef struct WasmInstance {
  struct WasmInstance *next;
  wasm_module_inst_t instance;
  wasm_exec_env_t environment;
  JSValue *functions;  // the imported functions, by function import index
  uint32_t function_count;
  JSValue buffer;  // the ArrayBuffer over the linear memory, while that is where and as large as it was
  void *base;
  uint64_t size;
  JSValue thrown;  // what an imported function threw, until the call that reached it returns
  bool has_thrown;
} WasmInstance;

static JSContext *wasm_context;
static WasmInstance *wasm_instances;
static WasmInstance *wasm_instantiating;  // a start function runs before its instance has a record

static void *wasm_pointer(JSContext *context, JSValueConst value) {
  int64_t address = 0;
  JS_ToInt64(context, &address, value);
  return (void *)(uintptr_t)address;
}

static wasm_valkind_t wasm_kind(uint8_t type) {
  return type == VALUE_TYPE_I32 ? WASM_I32 : type == VALUE_TYPE_I64 ? WASM_I64
       : type == VALUE_TYPE_F32 ? WASM_F32 : type == VALUE_TYPE_F64 ? WASM_F64 : WASM_EXTERNREF;
}

static int wasm_from_js(JSContext *context, JSValueConst value, wasm_val_t *out) {
  double number;
  switch (out->kind) {
    case WASM_I32: return JS_ToInt32(context, &out->of.i32, value);
    case WASM_I64: return JS_ToBigInt64(context, &out->of.i64, value);
    case WASM_F64: return JS_ToFloat64(context, &out->of.f64, value);
    case WASM_F32:
      if (JS_ToFloat64(context, &number, value)) return -1;
      out->of.f32 = (float)number;
      return 0;
    default:
      JS_ThrowTypeError(context, "WebAssembly: reference and vector values do not cross to JavaScript here");
      return -1;
  }
}

static JSValue wasm_to_js(JSContext *context, const wasm_val_t *value) {
  switch (value->kind) {
    case WASM_I32: return JS_NewInt32(context, value->of.i32);
    case WASM_I64: return JS_NewBigInt64(context, value->of.i64);
    case WASM_F32: return JS_NewFloat64(context, value->of.f32);
    case WASM_F64: return JS_NewFloat64(context, value->of.f64);
    default: return JS_ThrowTypeError(context, "WebAssembly: reference and vector values do not cross to JavaScript here");
  }
}

// memory.grow may move the memory: the buffer JavaScript holds is detached
// before JavaScript runs again, and the next read of `buffer` makes a new one.
static void wasm_sync_memory(JSContext *context, WasmInstance *record) {
  if (JS_IsUndefined(record->buffer)) return;
  wasm_memory_inst_t memory = wasm_runtime_get_default_memory(record->instance);
  if (wasm_memory_get_base_address(memory) == record->base &&
      wasm_memory_get_cur_page_count(memory) * wasm_memory_get_bytes_per_page(memory) == record->size) return;
  JS_DetachArrayBuffer(context, record->buffer);
  JS_FreeValue(context, record->buffer);
  record->buffer = JS_UNDEFINED;
}

// Every imported function of every module is this one; the attachment is its
// index among the module's function imports. Arguments arrive one to a slot,
// and the result leaves in the first.
static void wasm_call_import(wasm_exec_env_t environment, uint64_t *slots) {
  JSContext *context = wasm_context;
  wasm_module_inst_t instance = wasm_runtime_get_module_inst(environment);
  WasmInstance *record = wasm_runtime_get_custom_data(instance);
  if (record == NULL) record = wasm_instantiating;
  uint32_t index = (uint32_t)(uintptr_t)wasm_runtime_get_function_attachment(environment);
  WASMFuncType *type = ((WASMModuleInstance *)instance)->module->import_functions[index].u.function.func_type;
  JSValue arguments[type->param_count + 1];
  JSValue result = JS_UNDEFINED;
  wasm_val_t value;
  uint32_t count = 0;
  for (; count < type->param_count && !JS_IsException(result); count++) {
    value.kind = wasm_kind(type->types[count]);
    memcpy(&value.of, &slots[count], sizeof value.of);
    arguments[count] = result = wasm_to_js(context, &value);
  }
  if (!JS_IsException(result)) {
    wasm_sync_memory(context, record);
    result = JS_Call(context, record->functions[index], JS_UNDEFINED, (int)count, arguments);
  }
  while (count > 0) JS_FreeValue(context, arguments[--count]);
  if (!JS_IsException(result) && type->result_count > 0) {
    value.kind = wasm_kind(type->types[type->param_count]);
    if (wasm_from_js(context, result, &value) == 0) {
      memcpy(slots, &value.of, sizeof value.of);
    } else {
      JS_FreeValue(context, result);
      result = JS_EXCEPTION;
    }
  }
  if (JS_IsException(result)) {
    record->thrown = JS_GetException(context);
    record->has_thrown = true;
    wasm_runtime_set_exception(instance, "an imported function threw");
  }
  JS_FreeValue(context, result);
}

// What ended a call into Wasm: the value an imported function threw, or a trap.
static JSValue wasm_throw(JSContext *context, WasmInstance *record, const char *trap) {
  if (record->has_thrown) {
    record->has_thrown = false;
    return JS_Throw(context, record->thrown);
  }
  if (strncmp(trap, "Exception: ", 11) == 0) trap += 11;
  JSValue global = JS_GetGlobalObject(context);
  JSValue namespace = JS_GetPropertyStr(context, global, "WebAssembly");
  JSValue constructor = JS_GetPropertyStr(context, namespace, "RuntimeError");
  JSValue message = JS_NewString(context, trap);
  JSValue error = JS_CallConstructor(context, constructor, 1, &message);
  JS_FreeValue(context, message);
  JS_FreeValue(context, constructor);
  JS_FreeValue(context, namespace);
  JS_FreeValue(context, global);
  return JS_IsException(error) ? error : JS_Throw(context, error);
}

static JSValue js_wasm_call(JSContext *context, JSValueConst this_value, int argc, JSValueConst *argv,
                            int magic, JSValueConst *data) {
  (void)this_value;
  (void)magic;
  WasmInstance *record = wasm_pointer(context, data[0]);
  wasm_function_inst_t function = wasm_pointer(context, data[1]);
  uint32_t parameter_count = wasm_func_get_param_count(function, record->instance);
  uint32_t result_count = wasm_func_get_result_count(function, record->instance);
  wasm_valkind_t kinds[parameter_count + 1];
  wasm_val_t arguments[parameter_count + 1], results[result_count + 1];
  wasm_func_get_param_types(function, record->instance, kinds);
  for (uint32_t index = 0; index < parameter_count; index++) {
    arguments[index].kind = kinds[index];
    if (wasm_from_js(context, index < (uint32_t)argc ? argv[index] : JS_UNDEFINED, &arguments[index])) return JS_EXCEPTION;
  }
  bool returned = wasm_runtime_call_wasm_a(record->environment, function, result_count, results, parameter_count, arguments);
  wasm_sync_memory(context, record);
  if (!returned) {
    JSValue thrown = wasm_throw(context, record, wasm_runtime_get_exception(record->instance));
    wasm_runtime_clear_exception(record->instance);
    return thrown;
  }
  if (result_count == 0) return JS_UNDEFINED;
  if (result_count == 1) return wasm_to_js(context, &results[0]);
  JSValue values = JS_NewArray(context);
  for (uint32_t index = 0; index < result_count; index++)
    JS_SetPropertyUint32(context, values, index, wasm_to_js(context, &results[index]));
  return values;
}

static JSValue wasm_function_object(JSContext *context, WasmInstance *record, wasm_function_inst_t function) {
  JSValue data[2] = { JS_NewInt64(context, (int64_t)(uintptr_t)record), JS_NewInt64(context, (int64_t)(uintptr_t)function) };
  return JS_NewCFunctionData(context, js_wasm_call, (int)wasm_func_get_param_count(function, record->instance), 0, 2, data);
}

static bool wasm_started(void) {
  static bool started;
  if (started) return true;
  RuntimeInitArgs arguments = { .mem_alloc_type = Alloc_With_System_Allocator, .running_mode = Mode_Interp };
  started = wasm_runtime_full_init(&arguments);
  // The interpreter's warnings would go to the program's standard output.
  wasm_runtime_set_log_level(WASM_LOG_LEVEL_FATAL);
  return started;
}

static const char *const wasm_kinds[] = { "function", "table", "memory", "global" };

// wasmCompile(Uint8Array, keep): the module's record, or a string saying why
// the bytes are no module this interpreter runs. Without keep it only checks.
static JSValue js_wasm_compile(JSContext *context, JSValueConst this_value, int argc, JSValueConst *argv) {
  (void)this_value;
  (void)argc;
  size_t size = 0;
  uint8_t *source = JS_GetUint8Array(context, &size, argv[0]);
  if (source == NULL) return JS_EXCEPTION;
  // The loader keeps pointers into the bytes it is given.
  uint8_t *bytes = malloc(size + 1);
  if (bytes == NULL || !wasm_started()) return JS_ThrowOutOfMemory(context);
  memcpy(bytes, source, size);
  char error[192] = "";
  wasm_module_t module = wasm_runtime_load(bytes, (uint32_t)size, error, sizeof error);
  if (module == NULL || !JS_ToBool(context, argv[1])) {
    if (module != NULL) wasm_runtime_unload(module);
    free(bytes);
    return module == NULL ? JS_NewString(context, error) : JS_UNDEFINED;
  }
  WASMModule *loaded = (WASMModule *)module;
  for (uint32_t index = 0; index < loaded->import_function_count; index++) {
    WASMFunctionImport *import = &loaded->import_functions[index].u.function;
    if (import->func_type->result_count > 1)
      return JS_NewString(context, "an imported function with several results is not supported");
    import->func_ptr_linked = wasm_call_import;
    import->signature = NULL;
    import->attachment = (void *)(uintptr_t)index;
    import->call_conv_raw = true;
  }
  JSValue imports = JS_NewArray(context), exports = JS_NewArray(context);
  for (int32_t index = 0; index < wasm_runtime_get_import_count(module); index++) {
    wasm_import_t import;
    wasm_runtime_get_import_type(module, index, &import);
    JSValue row[3] = { JS_NewString(context, import.module_name), JS_NewString(context, import.name),
                       JS_NewString(context, wasm_kinds[import.kind]) };
    JS_SetPropertyUint32(context, imports, (uint32_t)index, JS_NewArrayFrom(context, 3, row));
  }
  for (int32_t index = 0; index < wasm_runtime_get_export_count(module); index++) {
    wasm_export_t export;
    wasm_runtime_get_export_type(module, index, &export);
    JSValue row[2] = { JS_NewString(context, export.name), JS_NewString(context, wasm_kinds[export.kind]) };
    JS_SetPropertyUint32(context, exports, (uint32_t)index, JS_NewArrayFrom(context, 2, row));
  }
  JSValue record = JS_NewObject(context);
  JS_SetPropertyStr(context, record, "handle", JS_NewInt64(context, (int64_t)(uintptr_t)module));
  JS_SetPropertyStr(context, record, "imports", imports);
  JS_SetPropertyStr(context, record, "exports", exports);
  return record;
}

// wasmInstantiate(module handle, the imported functions in import order): the
// instance's handle, or a string saying why it could not be made. What an
// imported function throws under the start function is thrown on.
static JSValue js_wasm_instantiate(JSContext *context, JSValueConst this_value, int argc, JSValueConst *argv) {
  (void)this_value;
  (void)argc;
  wasm_module_t module = wasm_pointer(context, argv[0]);
  WasmInstance *record = calloc(1, sizeof *record);
  if (record == NULL) return JS_ThrowOutOfMemory(context);
  record->buffer = record->thrown = JS_UNDEFINED;
  record->function_count = ((WASMModule *)module)->import_function_count;
  record->functions = calloc(record->function_count + 1, sizeof *record->functions);
  if (record->functions == NULL) return JS_ThrowOutOfMemory(context);
  for (uint32_t index = 0; index < record->function_count; index++)
    record->functions[index] = JS_GetPropertyUint32(context, argv[1], index);
  record->next = wasm_instances;
  wasm_instances = record;
  char error[192] = "";
  WasmInstance *outer = wasm_instantiating;
  wasm_instantiating = record;
  record->instance = wasm_runtime_instantiate(module, WASM_STACK_BYTES, 0, error, sizeof error);
  wasm_instantiating = outer;
  if (record->instance == NULL) return record->has_thrown ? wasm_throw(context, record, error) : JS_NewString(context, error);
  wasm_runtime_set_custom_data(record->instance, record);
  record->environment = wasm_runtime_create_exec_env(record->instance, WASM_STACK_BYTES);
  if (record->environment == NULL) return JS_ThrowOutOfMemory(context);
  return JS_NewInt64(context, (int64_t)(uintptr_t)record);
}

// wasmFunction(instance, name): the exported function.
static JSValue js_wasm_function(JSContext *context, JSValueConst this_value, int argc, JSValueConst *argv) {
  (void)this_value;
  (void)argc;
  WasmInstance *record = wasm_pointer(context, argv[0]);
  const char *name = JS_ToCString(context, argv[1]);
  if (name == NULL) return JS_EXCEPTION;
  wasm_function_inst_t function = wasm_runtime_lookup_function(record->instance, name);
  JS_FreeCString(context, name);
  return wasm_function_object(context, record, function);
}

// wasmBuffer(instance): the ArrayBuffer that is the instance's memory, the same one until the memory grows.
static JSValue js_wasm_buffer(JSContext *context, JSValueConst this_value, int argc, JSValueConst *argv) {
  (void)this_value;
  (void)argc;
  WasmInstance *record = wasm_pointer(context, argv[0]);
  wasm_sync_memory(context, record);
  if (JS_IsUndefined(record->buffer)) {
    wasm_memory_inst_t memory = wasm_runtime_get_default_memory(record->instance);
    record->base = wasm_memory_get_base_address(memory);
    record->size = wasm_memory_get_cur_page_count(memory) * wasm_memory_get_bytes_per_page(memory);
    record->buffer = JS_NewArrayBuffer(context, record->base, record->size, 0, NULL, NULL, false);
  }
  return JS_DupValue(context, record->buffer);
}

// wasmGrow(instance, pages): the memory's size in pages before it grew.
static JSValue js_wasm_grow(JSContext *context, JSValueConst this_value, int argc, JSValueConst *argv) {
  (void)this_value;
  (void)argc;
  WasmInstance *record = wasm_pointer(context, argv[0]);
  uint32_t pages = 0;
  if (JS_ToUint32(context, &pages, argv[1])) return JS_EXCEPTION;
  wasm_memory_inst_t memory = wasm_runtime_get_default_memory(record->instance);
  uint64_t before = wasm_memory_get_cur_page_count(memory);
  if (!wasm_memory_enlarge(memory, pages)) return JS_ThrowRangeError(context, "WebAssembly.Memory.grow: the memory cannot grow by %u pages", pages);
  wasm_sync_memory(context, record);
  return JS_NewInt64(context, (int64_t)before);
}

// wasmGlobal(instance, name): the exported global's value; with a third argument, sets it.
static JSValue js_wasm_global(JSContext *context, JSValueConst this_value, int argc, JSValueConst *argv) {
  (void)this_value;
  WasmInstance *record = wasm_pointer(context, argv[0]);
  const char *name = JS_ToCString(context, argv[1]);
  if (name == NULL) return JS_EXCEPTION;
  wasm_global_inst_t global;
  bool found = wasm_runtime_get_export_global_inst(record->instance, name, &global);
  JS_FreeCString(context, name);
  if (!found) return JS_ThrowReferenceError(context, "WebAssembly: no such exported global");
  wasm_val_t value = { .kind = global.kind };
  size_t size = global.kind == WASM_I32 || global.kind == WASM_F32 ? 4 : 8;
  if (argc < 3) {
    memcpy(&value.of, global.global_data, size);
    return wasm_to_js(context, &value);
  }
  if (!global.is_mutable) return JS_ThrowTypeError(context, "WebAssembly.Global: the global is immutable");
  if (wasm_from_js(context, argv[2], &value)) return JS_EXCEPTION;
  memcpy(global.global_data, &value.of, size);
  return JS_UNDEFINED;
}

// wasmTable(instance, name): the exported table's length; with an index, the function there or null.
static JSValue js_wasm_table(JSContext *context, JSValueConst this_value, int argc, JSValueConst *argv) {
  (void)this_value;
  WasmInstance *record = wasm_pointer(context, argv[0]);
  const char *name = JS_ToCString(context, argv[1]);
  if (name == NULL) return JS_EXCEPTION;
  wasm_table_inst_t table;
  bool found = wasm_runtime_get_export_table_inst(record->instance, name, &table);
  JS_FreeCString(context, name);
  if (!found) return JS_ThrowReferenceError(context, "WebAssembly: no such exported table");
  if (argc < 3) return JS_NewUint32(context, table.cur_size);
  uint32_t index = 0;
  if (JS_ToUint32(context, &index, argv[2])) return JS_EXCEPTION;
  if (index >= table.cur_size) return JS_ThrowRangeError(context, "WebAssembly.Table.get: index %u is outside the table", index);
  if (table.elem_kind != WASM_FUNCREF) return JS_ThrowTypeError(context, "WebAssembly.Table.get: only tables of functions are supported");
  // An element is a function's index, or all ones (wasm_table_get_func_inst knows only 32 of them as null).
  uint32_t function = (uint32_t)((table_elem_type_t *)table.elems)[index];
  if (function == NULL_REF) return JS_NULL;
  return wasm_function_object(context, record, ((WASMModuleInstance *)record->instance)->e->functions + function);
}

int dolly_wasm_install(JSContext *context, JSValueConst dolly) {
  static const struct { const char *name; JSCFunction *function; int length; } functions[] = {
    {"wasmCompile", js_wasm_compile, 2}, {"wasmInstantiate", js_wasm_instantiate, 2},
    {"wasmFunction", js_wasm_function, 2}, {"wasmBuffer", js_wasm_buffer, 1}, {"wasmGrow", js_wasm_grow, 2},
    {"wasmGlobal", js_wasm_global, 3}, {"wasmTable", js_wasm_table, 3},
  };
  wasm_context = context;
  for (size_t index = 0; index < sizeof functions / sizeof *functions; index++)
    if (JS_SetPropertyStr(context, dolly, functions[index].name,
                          JS_NewCFunction(context, functions[index].function, functions[index].name, functions[index].length)) < 0) return -1;
  return 0;
}

// The values the instances hold, given back before the context is freed.
void dolly_wasm_release(JSContext *context) {
  for (WasmInstance *record = wasm_instances; record != NULL; record = record->next) {
    for (uint32_t index = 0; index < record->function_count; index++) JS_FreeValue(context, record->functions[index]);
    JS_FreeValue(context, record->buffer);
    if (record->has_thrown) JS_FreeValue(context, record->thrown);
  }
  wasm_instances = NULL;
}
