// The configuration of stb_image on modus (src/md/c_packages.md). The entry
// includes this header before stb_image.h: each macro here is a macro of
// stb_image itself, so the library reads no file and no host header.
#ifndef STB_IMAGE_CONF_H
#define STB_IMAGE_CONF_H

#include "modus_thin_libc.h"

// Plan value: the largest width and the largest height of an image. The
// RGBA8 pixels of the largest image are 16384 * 16384 * 4 = 1 GiB, which the
// int sizes of stb_image hold.
#define STB_IMAGE_DIMENSION_LIMIT 16384
#define STBI_MAX_DIMENSIONS STB_IMAGE_DIMENSION_LIMIT

// The functions of stb_image are static: the exports of the entry are the
// only symbols of the module, and the compiler drops the code they never call.
#define STB_IMAGE_STATIC

// Memory input only, 8-bit output only.
#define STBI_NO_STDIO
#define STBI_NO_LINEAR
#define STBI_NO_HDR

// The formats that the test decodes with real data.
#define STBI_ONLY_PNG
#define STBI_ONLY_BMP
#define STBI_ONLY_TGA

// The SSE2 code reads emmintrin.h, a header of the compiler that a module
// does not read (-nostdinc). The failure text is a static variable: a module
// has no thread-local storage, and the entry clears it at each call.
#define STBI_NO_SIMD
#define STBI_NO_THREAD_LOCALS

// The assertions of stb_image check its own state, not the input: a refused
// input goes through stbi__err, which the entry turns into a refusal.
#define STBI_ASSERT(condition) ((void)0)

// Each allocation uses the heap of the call (modus_heap_use).
#define STBI_MALLOC(size) malloc(size)
#define STBI_REALLOC(address, size) realloc((address), (size))
#define STBI_FREE(address) free(address)

#endif
