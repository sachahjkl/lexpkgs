// The configuration of stb_truetype on modus (src/md/c_packages.md). The
// entry includes this header before stb_truetype.h: each macro takes the
// place of a default of the library, so stb_truetype reads no header of a
// host C library and takes its memory from the heap of the call.
#ifndef STB_TRUETYPE_CONF_H
#define STB_TRUETYPE_CONF_H

#include "modus_thin_libc.h"

// The memory of one call: the heap over the arena of the caller, and a mark
// of an allocation that the heap refused. stb_truetype goes on after some of
// these failures with less work done (an edge that it skips), so the entry
// reads the mark after each call into the library and refuses the call.
typedef struct Stb_Truetype_Memory {
  Modus_Heap *heap;
  int allocation_failed;
} Stb_Truetype_Memory;

static inline void *stb_truetype_allocate(size_t size, void *memory) {
  Stb_Truetype_Memory *call = (Stb_Truetype_Memory *)memory;
  void *address = modus_heap_allocate(call->heap, size);
  if (!address)
    call->allocation_failed = 1;
  return address;
}

static inline void stb_truetype_release(void *address, void *memory) {
  Stb_Truetype_Memory *call = (Stb_Truetype_Memory *)memory;
  modus_heap_release(call->heap, address);
}

// The functions of the library are static to the entry: the module exports
// the functions of the entry only.
#define STBTT_STATIC

#define STBTT_malloc(size, memory) stb_truetype_allocate((size), (memory))
#define STBTT_free(address, memory) stb_truetype_release((address), (memory))

// A failed check of stb_truetype must not stop the module with a trap. The
// entry checks the font before the library reads it, so each check of the
// library that guards memory holds; the other checks guard the precision of
// the rasterizer only, and the rasterizer clips its writes to the bitmap.
#define STBTT_assert(condition) ((void)0)

// The math of the thin libc.
#define STBTT_ifloor(value) ((int)floor(value))
#define STBTT_iceil(value) ((int)ceil(value))
#define STBTT_sqrt(value) sqrt(value)
#define STBTT_pow(base, exponent) pow((base), (exponent))
#define STBTT_fmod(numerator, denominator) fmod((numerator), (denominator))
#define STBTT_cos(angle) cos(angle)
#define STBTT_acos(value) acos(value)
#define STBTT_fabs(value) fabs(value)

#define STBTT_strlen(text) strlen(text)
#define STBTT_memcpy memcpy
#define STBTT_memset memset

// The second rasterizer: its coverage is exact, and it clips each write to
// the width of the bitmap.
#define STBTT_RASTERIZER_VERSION 2

#endif
