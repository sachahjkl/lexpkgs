// The configuration of Lua 5.4.7 on modus (src/md/c_packages.md). The patch
// 0001 adds one line to the end of luaconf.h, in its section "Local
// configuration":
//
//   #include "lua_conf.h"
//
// so each definition here comes after the one of luaconf.h and replaces it.
// lauxlib.h reads lua_writestring and its kin only when they are not defined.
// The recipe compiles no io, os or loadlib library, so this header configures
// none of their host calls.
#ifndef LUA_CONF_H
#define LUA_CONF_H

#include <stddef.h>

// No part of the host: no POSIX, no Linux, no dynamic library, no line editor.
#undef LUA_USE_POSIX
#undef LUA_USE_LINUX
#undef LUA_USE_MACOSX
#undef LUA_USE_DLOPEN
#undef LUA_USE_READLINE
#undef LUA_DL_DLOPEN

// The output of print and the messages of the auxiliary library go to the
// bytes that the caller lends for the call (lua_output.c), not to a standard
// stream.
void lua_glue_output_write(const char *bytes, size_t count);
void lua_glue_diagnostic_write(const char *format, const char *argument);

#undef lua_writestring
#undef lua_writeline
#undef lua_writestringerror
#define lua_writestring(bytes, count) lua_glue_output_write((bytes), (count))
#define lua_writeline() lua_glue_output_write("\n", 1)
#define lua_writestringerror(format, argument) lua_glue_diagnostic_write((format), (argument))

// The one locale is "C".
#undef lua_getlocaledecpoint
#define lua_getlocaledecpoint() ('.')

// The thin libc has no "%a": with no lua_number2strx, string.format("%a")
// uses the conversion that Lua writes itself.
#undef lua_number2strx

// The seed of the hashes of strings is a constant: a module reads no clock,
// and two runs give the same order of a table.
#undef luai_makeseed
#define luai_makeseed(state) ((void)(state), (unsigned int)0x6d6f6475u)

#endif
