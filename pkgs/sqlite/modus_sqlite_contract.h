// Zero-POSIX store-backed VFS contract for SQLite 3.54.1 on modus (SQLITE_OS_OTHER=1).
// All database pages live in caller-lent buffers; modified 4 KiB pages are reported
// as coalesced Dirty_Range_Row records for atomic copy-on-write storage commits.
#ifndef MODUS_LEXPKGS_SQLITE_CONTRACT_H
#define MODUS_LEXPKGS_SQLITE_CONTRACT_H

#include <stddef.h>
#include <stdint.h>

// Format property: SQLite pages align to modus 4 KiB copy-on-write storage blocks.
enum { MODUS_SQLITE_PAGE_BYTES = 4096 };

typedef enum Modus_Sqlite_Value_Kind {
  MODUS_SQLITE_VALUE_NONE = 0,
  MODUS_SQLITE_VALUE_NULL = 1,
  MODUS_SQLITE_VALUE_INTEGER = 2,
  MODUS_SQLITE_VALUE_REAL_BITS = 3,
  MODUS_SQLITE_VALUE_TEXT = 4,
  MODUS_SQLITE_VALUE_BLOB = 5,
} Modus_Sqlite_Value_Kind;

typedef struct Modus_Sqlite_Open_Options {
  uint8_t fresh;
  uint8_t read_only;
  uint8_t reserved[2];
  uint32_t page_size;
  uint64_t random_seed;
  uint64_t database_bytes;
  uint32_t heap_bytes;
  uint32_t reserved_2;
} Modus_Sqlite_Open_Options;

typedef struct Modus_Sqlite_Session_Info {
  int64_t version_number;
  uint64_t database_bytes;
  uint64_t dirty_pages;
  uint32_t page_size;
  uint8_t open;
  uint8_t read_only;
  uint8_t reserved[2];
} Modus_Sqlite_Session_Info;

typedef struct Modus_Sqlite_Dirty_Range_Row {
  uint64_t byte_offset;
  uint64_t byte_length;
} Modus_Sqlite_Dirty_Range_Row;

#endif
