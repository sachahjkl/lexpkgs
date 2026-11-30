// The VFS of SQLite in the module of SQLite (src/md/c_packages.md): each file
// of a database is a region of memory. The main database is the bytes that the
// caller lends for one call; the journal and the temporary files are slots of
// scratch memory of the module. No path, no system call, no clock.
#ifndef SQLITE_VFS_H
#define SQLITE_VFS_H

#include "sqlite3.h"

// Inline capacity: the main database and the scratch slots of one session.
#define SQLITE_VFS_SLOT_LIMIT 8
// Inline capacity: the bytes of a file name, with the terminating zero.
#define SQLITE_VFS_NAME_LIMIT 64
// Format property: a sector is one 4 KiB block of the copy-on-write store of
// modus, so a dirty page is one block to commit.
#define SQLITE_VFS_SECTOR_SIZE 4096

// Plan value: the pages of the main database that the dirty bitmap tracks,
// 131072 pages of 4 KiB = 512 MiB. Computed: the bitmap holds one bit per page.
#define SQLITE_VFS_TRACKED_PAGE_LIMIT 131072
#define SQLITE_VFS_DIRTY_BITMAP_BYTES (SQLITE_VFS_TRACKED_PAGE_LIMIT / 8)

// The slot of the main database: always the first one.
#define SQLITE_VFS_MAIN_SLOT 0

// The lock levels of a file, with the values of the contract of SQLite.
typedef enum Sqlite_Vfs_Lock_Level {
  SQLITE_VFS_LOCK_NONE = SQLITE_LOCK_NONE,
  SQLITE_VFS_LOCK_SHARED = SQLITE_LOCK_SHARED,
  SQLITE_VFS_LOCK_RESERVED = SQLITE_LOCK_RESERVED,
  SQLITE_VFS_LOCK_PENDING = SQLITE_LOCK_PENDING,
  SQLITE_VFS_LOCK_EXCLUSIVE = SQLITE_LOCK_EXCLUSIVE,
} Sqlite_Vfs_Lock_Level;

// What xAccess asks, with the values of the contract of SQLite.
typedef enum Sqlite_Vfs_Access {
  SQLITE_VFS_ACCESS_EXISTS = SQLITE_ACCESS_EXISTS,
  SQLITE_VFS_ACCESS_READ_WRITE = SQLITE_ACCESS_READWRITE,
  SQLITE_VFS_ACCESS_READ = SQLITE_ACCESS_READ,
} Sqlite_Vfs_Access;

typedef struct Sqlite_Vfs_File Sqlite_Vfs_File;

// One file of the store: a fixed region of memory.
typedef struct Sqlite_Vfs_Slot {
  char name[SQLITE_VFS_NAME_LIMIT];
  unsigned char *bytes;
  sqlite3_int64 capacity;
  sqlite3_int64 size;
  int exists;
  int open_count;
  int shared_count;        // Open files of the slot at SHARED or above.
  Sqlite_Vfs_File *writer; // The one file at RESERVED or above, or 0.
} Sqlite_Vfs_Slot;

typedef struct Sqlite_Vfs_Store {
  Sqlite_Vfs_Slot slots[SQLITE_VFS_SLOT_LIMIT];
  int slot_count;
  unsigned int temporary_count;
  unsigned long long random_state;
  unsigned char *dirty_bitmap; // One bit per 4 KiB page of the main database.
  sqlite3_int64 dirty_page_limit;
  // The slot of the last write that its capacity refused, or -1: the glue
  // names the full memory in the error record.
  int full_slot;
} Sqlite_Vfs_Store;

struct Sqlite_Vfs_File {
  sqlite3_file base; // First: SQLite sees a Sqlite_Vfs_File as a sqlite3_file.
  Sqlite_Vfs_Store *store;
  Sqlite_Vfs_Slot *slot;
  Sqlite_Vfs_Lock_Level lock_level;
  int read_only;
  int delete_on_close;
};

typedef struct Sqlite_Vfs_Dirty_Range {
  unsigned long long byte_offset;
  unsigned long long byte_length;
} Sqlite_Vfs_Dirty_Range;

// Makes the store: the main database ("main.db") in the first slot, with no
// bytes until sqlite_vfs_bind_main, and the scratch slots of the given
// capacities after it, in order. Returns SQLITE_OK, or SQLITE_MISUSE when the
// capacities do not fit the scratch bytes or the count is past the limit.
int sqlite_vfs_store_init(Sqlite_Vfs_Store *store, sqlite3_int64 main_size, unsigned char *scratch_bytes,
                          sqlite3_int64 scratch_byte_count, const sqlite3_int64 *scratch_capacities,
                          int scratch_slot_count, unsigned char *dirty_bitmap, sqlite3_int64 dirty_page_limit,
                          unsigned long long random_seed);

// Binds the bytes of the main database for one call, or unbinds them
// (bytes = 0, capacity = 0): no pointer to the memory of the caller stays
// after the call.
void sqlite_vfs_bind_main(Sqlite_Vfs_Store *store, unsigned char *bytes, sqlite3_int64 capacity);

// The dirty 4 KiB pages inside the current size of the main database.
sqlite3_int64 sqlite_vfs_dirty_page_count(const Sqlite_Vfs_Store *store);

// The dirty pages of the main database as ranges of bytes: adjacent pages make
// one range, and each range ends at the current size. Writes the ranges when
// range_capacity holds them all, and returns their count in each case.
sqlite3_int64 sqlite_vfs_dirty_ranges(const Sqlite_Vfs_Store *store, Sqlite_Vfs_Dirty_Range *ranges,
                                      sqlite3_int64 range_capacity);

// Clears the dirty bits after the caller commits the ranges to its storage.
void sqlite_vfs_clear_dirty(Sqlite_Vfs_Store *store);

// SQLITE_OS_OTHER asks the program for sqlite3_os_init and sqlite3_os_end.
// The store is bound before sqlite3_initialize; with no store, the
// initialization fails.
void sqlite_vfs_bind_default_store(Sqlite_Vfs_Store *store);
int sqlite3_os_init(void);
int sqlite3_os_end(void);

#endif
