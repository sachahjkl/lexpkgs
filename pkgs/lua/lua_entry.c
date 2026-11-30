// The export of the module of Lua 5.4.7 (src/md/c_packages.md): each call
// runs one script in a new state whose memory is a heap over the arena that
// the caller lends, with the libraries that reach no host: base, coroutine,
// table, string, math and utf8. The call closes the state before it returns,
// so no state stays between two calls.
//
// The status of a script is a result of the run, not a failure of the call:
// a syntax error, a runtime error, a memory error during the run and an error
// in the error handler each give a Run_Summary row with that status, and the
// message of Lua in the diagnostic. The caller then gets the text of the
// diagnostic, which a failed call does not copy back. The call fails only
// when it cannot run: an empty script, a place that names no memory, or an
// arena too small to make a state with its libraries.
#include "lexpkgs_glue.h"
#include "lua_conf.h"
#include "lua_output.h"
#include "lauxlib.h"
#include "lua.h"
#include "lualib.h"

// The number of each export in lua.manifest, from 1: the operation of its
// error record.
enum Lua_Export {
  LUA_EXPORT_RUN = 1,
};

// The status of one run (enum Run_Status of lua.manifest).
typedef enum Lua_Run_Status {
  LUA_RUN_STATUS_OK = 0,
  LUA_RUN_STATUS_SYNTAX_ERROR = 1,
  LUA_RUN_STATUS_RUNTIME_ERROR = 2,
  LUA_RUN_STATUS_MEMORY_ERROR = 3,
  LUA_RUN_STATUS_HANDLER_ERROR = 4,
} Lua_Run_Status;

// One row of lua_run (record Run_Summary of lua.manifest). The byte counts
// follow the Append rule: they count each byte that the run wrote, also the
// bytes past the room of the place.
typedef struct Lua_Run_Summary {
  uint8_t status; // A Lua_Run_Status.
  uint8_t output_cut;
  uint8_t diagnostic_cut;
  uint8_t reserved[5];
  uint64_t output_bytes;
  uint64_t diagnostic_bytes;
  uint64_t heap_bytes_after_close; // 0 when lua_close gave back each block.
} Lua_Run_Summary;
_Static_assert(sizeof(Lua_Run_Summary) == 32U, "Lua_Run_Summary size");

// The message of an error object that is not a string. Lua converts a number
// to a string with an allocation, and an allocation outside a protected call
// can end the process; the glue reads strings only.
static const char lua_message_not_string[] = "(an error object that is not a string)";

// The load of the base library with the mode "t" always: Lua does not check
// the bytecode that it loads, so a binary chunk that a script builds can
// write outside the state. The upvalue is the load of the base library.
static int lua_glue_load_text(lua_State *state) {
  lua_settop(state, 4);
  lua_pushliteral(state, "t");
  lua_replace(state, 3);
  lua_pushvalue(state, lua_upvalueindex(1));
  lua_insert(state, 1);
  lua_call(state, 4, LUA_MULTRET);
  return lua_gettop(state);
}

static int lua_glue_open_libraries(lua_State *state) {
  static const luaL_Reg libraries[] = {
      {LUA_GNAME, luaopen_base},        {LUA_COLIBNAME, luaopen_coroutine}, {LUA_TABLIBNAME, luaopen_table},
      {LUA_STRLIBNAME, luaopen_string}, {LUA_MATHLIBNAME, luaopen_math},    {LUA_UTF8LIBNAME, luaopen_utf8},
  };
  for (size_t index = 0; index < sizeof libraries / sizeof libraries[0]; index++) {
    luaL_requiref(state, libraries[index].name, libraries[index].func, 1);
    lua_pop(state, 1);
  }
  lua_getglobal(state, "load");
  lua_pushcclosure(state, lua_glue_load_text, 1);
  lua_setglobal(state, "load");
  return 0;
}

static Lua_Run_Status lua_run_status_of(int status) {
  switch (status) {
  case LUA_OK:
    return LUA_RUN_STATUS_OK;
  case LUA_ERRSYNTAX:
    return LUA_RUN_STATUS_SYNTAX_ERROR;
  case LUA_ERRMEM:
    return LUA_RUN_STATUS_MEMORY_ERROR;
  case LUA_ERRERR:
    return LUA_RUN_STATUS_HANDLER_ERROR;
  default:
    return LUA_RUN_STATUS_RUNTIME_ERROR;
  }
}

static Modus_Answer lua_refuse_place(Modus_Error_Record *error, int64_t argument, uint64_t capacity) {
  return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, LUA_EXPORT_RUN, MODUS_ERROR_KIND_BAD_ADDRESS,
                     MODUS_ERROR_UNIT_BYTES, argument, (int64_t)capacity, 0, 0);
}

static Modus_Answer lua_refuse_arena(Modus_Error_Record *error, Glue_Place arena) {
  return glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, LUA_EXPORT_RUN, MODUS_ERROR_KIND_FULL,
                     MODUS_ERROR_UNIT_BYTES, 4, (int64_t)arena.count, 0, 0);
}

Modus_Answer lua_run(const Glue_Text *script_text, Glue_Place *output_place, Glue_Place *diagnostic_place,
                     Glue_Place *arena_place, Glue_Place *summary_place, Modus_Error_Record *error) {
  Glue_Text script = glue_text_read(script_text);
  Glue_Place output = glue_place_read(output_place);
  Glue_Place diagnostic = glue_place_read(diagnostic_place);
  Glue_Place arena = glue_place_read(arena_place);
  Glue_Place summary = glue_place_read(summary_place);
  if (script.address == 0 && script.count != 0)
    return lua_refuse_place(error, 1, script.count);
  if (script.count == 0)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, LUA_EXPORT_RUN, MODUS_ERROR_KIND_EMPTY,
                       MODUS_ERROR_UNIT_BYTES, 1, 0, 0, 0);
  if (!glue_place_valid(output))
    return lua_refuse_place(error, 2, output.capacity);
  if (!glue_place_valid(diagnostic))
    return lua_refuse_place(error, 3, diagnostic.capacity);
  if (!glue_place_valid(arena))
    return lua_refuse_place(error, 4, arena.capacity);
  if (!glue_place_valid(summary))
    return lua_refuse_place(error, 5, summary.capacity);

  Modus_Heap heap;
  if (!glue_heap_open(&heap, arena))
    return lua_refuse_arena(error, arena);
  lua_glue_output_bind(output, diagnostic);
  // luaL_newstate allocates with realloc and free of the thin libc: the heap
  // that glue_heap_open chose.
  lua_State *state = luaL_newstate();
  if (!state) {
    glue_heap_close(&heap);
    return lua_refuse_arena(error, arena);
  }
  // The libraries open in a protected call: a memory error there ends the
  // call with a refusal, not with the panic function of Lua.
  lua_pushcfunction(state, lua_glue_open_libraries);
  if (lua_pcall(state, 0, 0, 0) != LUA_OK) {
    lua_close(state);
    glue_heap_close(&heap);
    return lua_refuse_arena(error, arena);
  }
  // The mode "t" refuses a binary chunk, as lua_glue_load_text does.
  int status =
      luaL_loadbufferx(state, (const char *)(uintptr_t)script.address, (size_t)script.count, "=script", "t");
  if (status == LUA_OK)
    status = lua_pcall(state, 0, 0, 0);
  if (status != LUA_OK) {
    size_t length = sizeof lua_message_not_string - 1;
    const char *message = lua_message_not_string;
    if (lua_type(state, -1) == LUA_TSTRING)
      message = lua_tolstring(state, -1, &length);
    lua_glue_diagnostic_append(message, length);
  }
  lua_close(state);
  size_t live_bytes = glue_heap_close(&heap);

  Lua_Output_Facts output_facts = lua_glue_output_facts();
  Lua_Output_Facts diagnostic_facts = lua_glue_diagnostic_facts();
  if (glue_append_room(summary) >= 1) {
    Lua_Run_Summary *row = (Lua_Run_Summary *)(uintptr_t)summary.address + summary.count;
    *row = (Lua_Run_Summary){(uint8_t)lua_run_status_of(status),
                             (uint8_t)(output_facts.cut != 0),
                             (uint8_t)(diagnostic_facts.cut != 0),
                             {0},
                             output_facts.length,
                             diagnostic_facts.length,
                             (uint64_t)live_bytes};
  }
  glue_append_count(summary_place, summary, 1);
  glue_append_count(output_place, output, output_facts.length);
  glue_append_count(diagnostic_place, diagnostic, diagnostic_facts.length);
  return glue_success((int64_t)output_facts.length);
}
