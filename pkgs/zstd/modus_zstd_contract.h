// Zero-POSIX frame compression and decompression contract for Zstandard 1.5.7 on modus.
// All compression contexts allocate exclusively from a caller-lent arena bound by zstd_heap_bind.
#ifndef MODUS_LEXPKGS_ZSTD_CONTRACT_H
#define MODUS_LEXPKGS_ZSTD_CONTRACT_H

#include <stddef.h>
#include <stdint.h>

// Format property: Zstandard frame magic number in little-endian byte order.
enum { MODUS_ZSTD_FRAME_MAGIC = 0xFD2FB528U };
// Format property: Zstandard compression level bounds supported by the codec.
enum { MODUS_ZSTD_LEVEL_MIN = -5, MODUS_ZSTD_LEVEL_MAX = 19 };

typedef enum Modus_Zstd_Status {
  MODUS_ZSTD_OK = 0,
  MODUS_ZSTD_ARENA_UNBOUND = 1,
  MODUS_ZSTD_LEVEL_OUT_OF_RANGE = 2,
  MODUS_ZSTD_OUTPUT_TOO_SMALL = 3,
  MODUS_ZSTD_FRAME_CORRUPT = 4,
} Modus_Zstd_Status;

#endif
