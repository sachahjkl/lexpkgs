// The configuration of stb_image_write on modus (src/md/c_packages.md). The
// entry includes this header before stb_image_write.h: each macro here is a
// macro of stb_image_write itself, so the library writes no file and reads
// no host header.
#ifndef STB_IMAGE_WRITE_CONF_H
#define STB_IMAGE_WRITE_CONF_H

#include "modus_thin_libc.h"

// Plan value: the largest width and the largest height of an image. The
// RGBA8 pixels of the largest image are 16384 * 16384 * 4 = 1 GiB, which the
// int sizes of stb_image_write and of the module of stb_image hold.
#define STB_IMAGE_WRITE_DIMENSION_LIMIT 16384

// The functions and the settings of stb_image_write are static: the export of
// the entry is the only symbol of the module, and the compiler drops the code
// of the formats that it never calls (HDR and JPEG).
#define STB_IMAGE_WRITE_STATIC

// The callbacks only: no file.
#define STBI_WRITE_NO_STDIO

// The assertions of stb_image_write check its own state; the entry checks
// each argument before a call.
#define STBIW_ASSERT(condition) ((void)0)

// Each allocation of the PNG compression uses the heap of the call
// (modus_heap_use).
#define STBIW_MALLOC(size) malloc(size)
#define STBIW_REALLOC(address, size) realloc((address), (size))
#define STBIW_FREE(address) free(address)

#endif
