// Zero-POSIX sandboxed Lua 5.4.7 VM contract for modus.
// Scripts execute inside an isolated lua_State backed solely by a caller-lent arena,
// loading only base, coroutine, table, string, math, and utf8 (never io, os, or loadlib).
#ifndef MODUS_LEXPKGS_LUA_CONTRACT_H
#define MODUS_LEXPKGS_LUA_CONTRACT_H

#include <stddef.h>
#include <stdint.h>

typedef enum Modus_Lua_Run_Status {
  MODUS_LUA_STATUS_OK = 0,
  MODUS_LUA_STATUS_SYNTAX_ERROR = 1,
  MODUS_LUA_STATUS_RUNTIME_ERROR = 2,
  MODUS_LUA_STATUS_MEMORY_EXHAUSTED = 3,
  MODUS_LUA_STATUS_INVALID_REQUEST = 4,
} Modus_Lua_Run_Status;

typedef struct Modus_Lua_Script_Request {
  const uint8_t *script_bytes;
  uint64_t script_length;
  uint8_t *output_buffer;
  uint64_t output_capacity;
  uint64_t output_written;
  uint8_t *arena_buffer;
  uint64_t arena_bytes;
  uint64_t live_bytes_after_close;
} Modus_Lua_Script_Request;

#endif
