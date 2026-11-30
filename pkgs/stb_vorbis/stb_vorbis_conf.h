// The configuration of stb_vorbis on modus (src/md/c_packages.md). The recipe
// compiles stb_vorbis.c with this header first (force_include:
// stb_vorbis_conf.h), and the entry includes it after the glue.
#ifndef STB_VORBIS_CONF_H
#define STB_VORBIS_CONF_H

// The thin libc declares malloc and its kin before the macros below take
// their names, so its declarations stay intact.
#include "modus_thin_libc.h"
#include <assert.h>
#include <limits.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

// Memory streams only, and the pull interface only.
#define STB_VORBIS_NO_STDIO 1
#define STB_VORBIS_NO_PUSHDATA_API 1

// Plan value: the channels of a stream that the decoder takes, the default of
// stb_vorbis. A stream of more channels fails with VORBIS_too_many_channels.
#define STB_VORBIS_MAX_CHANNELS 16

// The entry gives each decoder an arena (stb_vorbis_alloc), so stb_vorbis
// takes its setup memory and its temporary memory there. Its other paths call
// malloc and alloca only without an arena; here they get no memory, so a
// missed arena fails with VORBIS_outofmem and never reaches a heap or the
// stack of the caller.
static inline void *stb_vorbis_glue_no_memory(size_t size) {
  (void)size;
  return 0;
}
#define malloc(size) stb_vorbis_glue_no_memory(size)
#define realloc(address, size) ((void)(address), stb_vorbis_glue_no_memory(size))
#define free(address) ((void)(address))
#define alloca(size) stb_vorbis_glue_no_memory(size)

#endif
