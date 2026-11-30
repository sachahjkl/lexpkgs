// The output of Lua on modus: print writes into bytes that the caller lends,
// and a write past their end is cut and counted, never lost in silence. The
// streams are static because Lua calls lua_writestring with no state: the
// entry binds them at the start of each run (src/md/c_packages.md, "Static
// state").
#include "lua_output.h"
#include "lua_conf.h"

typedef struct Lua_Output_Sink {
  uint8_t *bytes;
  uint64_t room;
  uint64_t length; // Each byte written, also the bytes past room.
  int cut;         // A byte that Lua wrote is not in the place.
} Lua_Output_Sink;

static Lua_Output_Sink lua_output_sink;
static Lua_Output_Sink lua_diagnostic_sink;

void lua_glue_output_bind(Glue_Place output, Glue_Place diagnostic) {
  lua_output_sink = (Lua_Output_Sink){glue_append_at(output), glue_append_room(output), 0, 0};
  lua_diagnostic_sink = (Lua_Output_Sink){glue_append_at(diagnostic), glue_append_room(diagnostic), 0, 0};
}

static void lua_sink_append(Lua_Output_Sink *sink, const char *bytes, size_t count) {
  uint64_t room = sink->length < sink->room ? sink->room - sink->length : 0;
  uint64_t taken = count < room ? count : room;
  if (taken > 0)
    memcpy(sink->bytes + sink->length, bytes, (size_t)taken);
  if (taken < count)
    sink->cut = 1;
  uint64_t length = sink->length + count;
  sink->length = length < sink->length ? UINT64_MAX : length;
}

void lua_glue_output_write(const char *bytes, size_t count) {
  if (bytes)
    lua_sink_append(&lua_output_sink, bytes, count);
}

void lua_glue_diagnostic_append(const char *bytes, size_t count) {
  if (bytes)
    lua_sink_append(&lua_diagnostic_sink, bytes, count);
}

void lua_glue_diagnostic_write(const char *format, const char *argument) {
  // Inline capacity: the longest message of the auxiliary library that one
  // write keeps. Lua formats each message itself before this write, so the
  // line holds one short sentence and the text of a warning.
  char line[256];
  int count = snprintf(line, sizeof line, format, argument);
  if (count < 0)
    return;
  // A message longer than the line keeps its start, and the run records a cut.
  size_t kept = (size_t)count < sizeof line ? (size_t)count : sizeof line - 1;
  lua_sink_append(&lua_diagnostic_sink, line, kept);
  if (kept < (size_t)count)
    lua_diagnostic_sink.cut = 1;
}

static Lua_Output_Facts lua_sink_facts(const Lua_Output_Sink *sink) {
  return (Lua_Output_Facts){sink->length, sink->cut};
}

Lua_Output_Facts lua_glue_output_facts(void) { return lua_sink_facts(&lua_output_sink); }
Lua_Output_Facts lua_glue_diagnostic_facts(void) { return lua_sink_facts(&lua_diagnostic_sink); }
