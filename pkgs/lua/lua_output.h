// The two output streams of one run of Lua: print writes to the output, and
// the auxiliary library and the error of the run write to the diagnostic.
#ifndef LUA_OUTPUT_H
#define LUA_OUTPUT_H

#include "lexpkgs_glue.h"

// The facts of one stream after a run. length counts each byte that Lua
// wrote, also the bytes past the room of the place: the Append rule of the
// module contract counts the full answer.
typedef struct Lua_Output_Facts {
  uint64_t length;
  int cut;
} Lua_Output_Facts;

// Binds both streams to the free bytes of two Append places for one run.
void lua_glue_output_bind(Glue_Place output, Glue_Place diagnostic);
// Appends bytes to the diagnostic stream with no format.
void lua_glue_diagnostic_append(const char *bytes, size_t count);
Lua_Output_Facts lua_glue_output_facts(void);
Lua_Output_Facts lua_glue_diagnostic_facts(void);

#endif
