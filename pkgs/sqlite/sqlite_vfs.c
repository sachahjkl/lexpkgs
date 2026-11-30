// The VFS of SQLite in the module of SQLite (src/md/c_packages.md). SQLite is
// built with SQLITE_OS_OTHER=1, so it reaches its files through this file
// only: each file is a slot of the store.
#include "sqlite_vfs.h"
#include "modus_thin_libc.h"

#define SQLITE_VFS_TEMPORARY_PREFIX "temporary-"
#define SQLITE_VFS_MAIN_NAME "main.db"

// xorshift has one fixed point, 0: a zero seed takes another constant.
#define SQLITE_VFS_ZERO_SEED_REPLACEMENT 0x9e3779b97f4a7c15ULL

// The border of the contract of SQLite: a word becomes its enum here, and a
// word that names no member is refused.
static int lock_level_of_word(int word, Sqlite_Vfs_Lock_Level *level) {
  switch (word) {
  case SQLITE_LOCK_NONE:
    *level = SQLITE_VFS_LOCK_NONE;
    return 1;
  case SQLITE_LOCK_SHARED:
    *level = SQLITE_VFS_LOCK_SHARED;
    return 1;
  case SQLITE_LOCK_RESERVED:
    *level = SQLITE_VFS_LOCK_RESERVED;
    return 1;
  case SQLITE_LOCK_PENDING:
    *level = SQLITE_VFS_LOCK_PENDING;
    return 1;
  case SQLITE_LOCK_EXCLUSIVE:
    *level = SQLITE_VFS_LOCK_EXCLUSIVE;
    return 1;
  }
  return 0;
}

static int access_of_word(int word, Sqlite_Vfs_Access *access) {
  switch (word) {
  case SQLITE_ACCESS_EXISTS:
    *access = SQLITE_VFS_ACCESS_EXISTS;
    return 1;
  case SQLITE_ACCESS_READWRITE:
    *access = SQLITE_VFS_ACCESS_READ_WRITE;
    return 1;
  case SQLITE_ACCESS_READ:
    *access = SQLITE_VFS_ACCESS_READ;
    return 1;
  }
  return 0;
}

static int page_is_dirty(const Sqlite_Vfs_Store *store, sqlite3_int64 page) {
  return (store->dirty_bitmap[page >> 3] & (unsigned char)(1U << (page & 7))) != 0;
}

static void dirty_mark_range(Sqlite_Vfs_Store *store, sqlite3_int64 start_byte, sqlite3_int64 end_byte) {
  if (end_byte <= start_byte)
    return;
  if (start_byte < 0)
    start_byte = 0;
  sqlite3_int64 first_page = start_byte / SQLITE_VFS_SECTOR_SIZE;
  sqlite3_int64 last_page = (end_byte - 1) / SQLITE_VFS_SECTOR_SIZE;
  if (last_page >= store->dirty_page_limit)
    last_page = store->dirty_page_limit - 1;
  for (sqlite3_int64 page = first_page; page <= last_page; page++)
    store->dirty_bitmap[page >> 3] |= (unsigned char)(1U << (page & 7));
}

static void dirty_clear_from_page(Sqlite_Vfs_Store *store, sqlite3_int64 first_page) {
  if (first_page < 0)
    first_page = 0;
  for (sqlite3_int64 page = first_page; page < store->dirty_page_limit; page++)
    store->dirty_bitmap[page >> 3] &= (unsigned char)~(1U << (page & 7));
}

static int slot_is_main(const Sqlite_Vfs_Store *store, const Sqlite_Vfs_Slot *slot) {
  return slot == &store->slots[SQLITE_VFS_MAIN_SLOT];
}

int sqlite_vfs_store_init(Sqlite_Vfs_Store *store, sqlite3_int64 main_size, unsigned char *scratch_bytes,
                          sqlite3_int64 scratch_byte_count, const sqlite3_int64 *scratch_capacities,
                          int scratch_slot_count, unsigned char *dirty_bitmap, sqlite3_int64 dirty_page_limit,
                          unsigned long long random_seed) {
  if (!store)
    return SQLITE_MISUSE;
  memset(store, 0, sizeof *store);
  store->full_slot = -1;
  if (main_size < 0 || !scratch_bytes || !scratch_capacities || scratch_slot_count <= 0 ||
      scratch_slot_count + 1 > SQLITE_VFS_SLOT_LIMIT || scratch_byte_count < 0 || !dirty_bitmap ||
      dirty_page_limit <= 0)
    return SQLITE_MISUSE;
  Sqlite_Vfs_Slot *main = &store->slots[SQLITE_VFS_MAIN_SLOT];
  strcpy(main->name, SQLITE_VFS_MAIN_NAME);
  main->exists = 1;
  main->size = main_size;
  sqlite3_int64 used = 0;
  for (int index = 0; index < scratch_slot_count; index++) {
    if (scratch_capacities[index] <= 0 || scratch_capacities[index] > scratch_byte_count - used)
      return SQLITE_MISUSE;
    store->slots[index + 1].bytes = scratch_bytes + used;
    store->slots[index + 1].capacity = scratch_capacities[index];
    used += scratch_capacities[index];
  }
  store->slot_count = scratch_slot_count + 1;
  store->dirty_bitmap = dirty_bitmap;
  store->dirty_page_limit = dirty_page_limit;
  memset(dirty_bitmap, 0, (size_t)((dirty_page_limit + 7) / 8));
  store->random_state = random_seed ? random_seed : SQLITE_VFS_ZERO_SEED_REPLACEMENT;
  return SQLITE_OK;
}

void sqlite_vfs_bind_main(Sqlite_Vfs_Store *store, unsigned char *bytes, sqlite3_int64 capacity) {
  if (!store || store->slot_count <= 0)
    return;
  store->slots[SQLITE_VFS_MAIN_SLOT].bytes = bytes;
  store->slots[SQLITE_VFS_MAIN_SLOT].capacity = capacity;
}

// The pages inside the current size of the main database: a page past the
// end after a shrink is no page to commit.
static sqlite3_int64 active_page_count(const Sqlite_Vfs_Store *store) {
  sqlite3_int64 size = store->slots[SQLITE_VFS_MAIN_SLOT].size;
  if (size <= 0)
    return 0;
  sqlite3_int64 pages = (size + SQLITE_VFS_SECTOR_SIZE - 1) / SQLITE_VFS_SECTOR_SIZE;
  return pages < store->dirty_page_limit ? pages : store->dirty_page_limit;
}

sqlite3_int64 sqlite_vfs_dirty_page_count(const Sqlite_Vfs_Store *store) {
  if (!store || !store->dirty_bitmap || store->slot_count <= 0)
    return 0;
  sqlite3_int64 pages = active_page_count(store);
  sqlite3_int64 count = 0;
  for (sqlite3_int64 page = 0; page < pages; page++)
    count += page_is_dirty(store, page);
  return count;
}

sqlite3_int64 sqlite_vfs_dirty_ranges(const Sqlite_Vfs_Store *store, Sqlite_Vfs_Dirty_Range *ranges,
                                      sqlite3_int64 range_capacity) {
  if (!store || !store->dirty_bitmap || store->slot_count <= 0)
    return 0;
  sqlite3_int64 size = store->slots[SQLITE_VFS_MAIN_SLOT].size;
  sqlite3_int64 pages = active_page_count(store);
  sqlite3_int64 total = 0;
  for (int pass = 0; pass < 2; pass++) {
    // The first pass counts; the second writes only when every range fits,
    // so a caller never reads a part of the ranges as all of them.
    if (pass == 1 && (!ranges || total > range_capacity))
      break;
    sqlite3_int64 written = 0;
    sqlite3_int64 page = 0;
    while (page < pages) {
      if (!page_is_dirty(store, page)) {
        page++;
        continue;
      }
      sqlite3_int64 run_start = page;
      while (page < pages && page_is_dirty(store, page))
        page++;
      sqlite3_int64 byte_offset = run_start * SQLITE_VFS_SECTOR_SIZE;
      sqlite3_int64 byte_end = page * SQLITE_VFS_SECTOR_SIZE;
      if (byte_end > size)
        byte_end = size;
      if (pass == 0) {
        total++;
      } else {
        ranges[written].byte_offset = (unsigned long long)byte_offset;
        ranges[written].byte_length = (unsigned long long)(byte_end - byte_offset);
        written++;
      }
    }
  }
  return total;
}

void sqlite_vfs_clear_dirty(Sqlite_Vfs_Store *store) {
  if (!store || !store->dirty_bitmap)
    return;
  memset(store->dirty_bitmap, 0, (size_t)((store->dirty_page_limit + 7) / 8));
}

static Sqlite_Vfs_Store *store_of(sqlite3_vfs *vfs) { return (Sqlite_Vfs_Store *)vfs->pAppData; }

static Sqlite_Vfs_Slot *slot_named(Sqlite_Vfs_Store *store, const char *name) {
  for (int index = 0; index < store->slot_count; index++)
    if (store->slots[index].exists && strcmp(store->slots[index].name, name) == 0)
      return &store->slots[index];
  return 0;
}

// A new file never takes the slot of the main database.
static Sqlite_Vfs_Slot *free_slot(Sqlite_Vfs_Store *store) {
  for (int index = SQLITE_VFS_MAIN_SLOT + 1; index < store->slot_count; index++)
    if (!store->slots[index].exists)
      return &store->slots[index];
  return 0;
}

// A deleted file leaves zeros: the bytes of the store are a function of the
// files that exist, so two runs give one image of the store.
static void slot_clear(Sqlite_Vfs_Slot *slot) {
  if (slot->bytes && slot->size > 0)
    memset(slot->bytes, 0, (size_t)slot->size);
  memset(slot->name, 0, sizeof slot->name);
  slot->size = 0;
  slot->exists = 0;
  slot->shared_count = 0;
  slot->writer = 0;
}

static Sqlite_Vfs_File *file_of(sqlite3_file *file) { return (Sqlite_Vfs_File *)file; }

// ---- The methods of a file ------------------------------------------------------

static int file_unlock(sqlite3_file *base, int word);

static int file_close(sqlite3_file *base) {
  Sqlite_Vfs_File *file = file_of(base);
  file_unlock(base, SQLITE_LOCK_NONE);
  Sqlite_Vfs_Slot *slot = file->slot;
  slot->open_count--;
  if (file->delete_on_close && slot->open_count == 0 && !slot_is_main(file->store, slot))
    slot_clear(slot);
  file->base.pMethods = 0;
  return SQLITE_OK;
}

// SQLite asks for zeros past the end of a file, and SQLITE_IOERR_SHORT_READ.
static int file_read(sqlite3_file *base, void *destination, int amount, sqlite3_int64 offset) {
  Sqlite_Vfs_Slot *slot = file_of(base)->slot;
  if (amount < 0 || offset < 0 || !destination)
    return SQLITE_IOERR_READ;
  if (slot->size > 0 && !slot->bytes)
    return SQLITE_IOERR_READ;
  sqlite3_int64 available = offset < slot->size ? slot->size - offset : 0;
  sqlite3_int64 taken = available < amount ? available : amount;
  if (taken > 0)
    memcpy(destination, slot->bytes + offset, (size_t)taken);
  if (taken < amount) {
    memset((unsigned char *)destination + taken, 0, (size_t)(amount - taken));
    return SQLITE_IOERR_SHORT_READ;
  }
  return SQLITE_OK;
}

static int file_full(Sqlite_Vfs_File *file) {
  file->store->full_slot = (int)(file->slot - file->store->slots);
  return SQLITE_FULL;
}

static int file_write(sqlite3_file *base, const void *source, int amount, sqlite3_int64 offset) {
  Sqlite_Vfs_File *file = file_of(base);
  Sqlite_Vfs_Slot *slot = file->slot;
  if (amount < 0 || offset < 0 || !source || file->read_only || !slot->bytes)
    return SQLITE_IOERR_WRITE;
  if (offset > slot->capacity || amount > slot->capacity - offset)
    return file_full(file);
  sqlite3_int64 dirty_start = offset;
  // The bytes between the end and the offset read as zeros, as in a file
  // that grows with a hole.
  if (offset > slot->size) {
    memset(slot->bytes + slot->size, 0, (size_t)(offset - slot->size));
    dirty_start = slot->size;
  }
  memcpy(slot->bytes + offset, source, (size_t)amount);
  if (offset + amount > slot->size)
    slot->size = offset + amount;
  if (slot_is_main(file->store, slot))
    dirty_mark_range(file->store, dirty_start, offset + amount);
  return SQLITE_OK;
}

static int file_truncate(sqlite3_file *base, sqlite3_int64 size) {
  Sqlite_Vfs_File *file = file_of(base);
  Sqlite_Vfs_Slot *slot = file->slot;
  if (size < 0 || file->read_only)
    return SQLITE_IOERR_TRUNCATE;
  if (size > slot->capacity)
    return file_full(file);
  if (!slot->bytes && (size > 0 || slot->size > 0))
    return SQLITE_IOERR_TRUNCATE;
  sqlite3_int64 old_size = slot->size;
  int main = slot_is_main(file->store, slot);
  // The bytes past the new end read as zeros when the file grows again, and
  // the store keeps no copy of what the file dropped.
  if (size > old_size) {
    memset(slot->bytes + old_size, 0, (size_t)(size - old_size));
    if (main)
      dirty_mark_range(file->store, old_size, size);
  } else if (size < old_size) {
    memset(slot->bytes + size, 0, (size_t)(old_size - size));
    if (main) {
      sqlite3_int64 kept_pages = (size + SQLITE_VFS_SECTOR_SIZE - 1) / SQLITE_VFS_SECTOR_SIZE;
      dirty_clear_from_page(file->store, kept_pages);
      if (size > 0 && (size % SQLITE_VFS_SECTOR_SIZE) != 0)
        dirty_mark_range(file->store, size - 1, size);
    }
  }
  slot->size = size;
  return SQLITE_OK;
}

// The store is memory: a write is done when it returns, and the caller makes
// the main database durable with the dirty ranges.
static int file_sync(sqlite3_file *base, int flags) {
  (void)base;
  (void)flags;
  return SQLITE_OK;
}

static int file_size(sqlite3_file *base, sqlite3_int64 *size) {
  if (!size)
    return SQLITE_IOERR_READ;
  *size = file_of(base)->slot->size;
  return SQLITE_OK;
}

// The locks of the files of one store, as SQLite describes them: many
// SHARED, one RESERVED, and EXCLUSIVE once each other SHARED is gone. PENDING
// is the state of a writer that waits for the readers to leave.
static int file_lock(sqlite3_file *base, int word) {
  Sqlite_Vfs_File *file = file_of(base);
  Sqlite_Vfs_Slot *slot = file->slot;
  Sqlite_Vfs_Lock_Level wanted;
  if (!lock_level_of_word(word, &wanted))
    return SQLITE_IOERR_LOCK;
  if (file->lock_level >= wanted)
    return SQLITE_OK;
  switch (wanted) {
  case SQLITE_VFS_LOCK_NONE:
    return SQLITE_OK;
  case SQLITE_VFS_LOCK_SHARED:
    if (slot->writer && slot->writer->lock_level >= SQLITE_VFS_LOCK_PENDING)
      return SQLITE_BUSY;
    slot->shared_count++;
    file->lock_level = SQLITE_VFS_LOCK_SHARED;
    return SQLITE_OK;
  case SQLITE_VFS_LOCK_RESERVED:
    if (file->lock_level != SQLITE_VFS_LOCK_SHARED)
      return SQLITE_IOERR_LOCK;
    if (slot->writer && slot->writer != file)
      return SQLITE_BUSY;
    slot->writer = file;
    file->lock_level = SQLITE_VFS_LOCK_RESERVED;
    return SQLITE_OK;
  case SQLITE_VFS_LOCK_PENDING:
    // SQLite never asks for PENDING: it is a step inside EXCLUSIVE.
    return SQLITE_IOERR_LOCK;
  case SQLITE_VFS_LOCK_EXCLUSIVE:
    if (file->lock_level < SQLITE_VFS_LOCK_SHARED)
      return SQLITE_IOERR_LOCK;
    if (slot->writer && slot->writer != file)
      return SQLITE_BUSY;
    slot->writer = file;
    if (slot->shared_count > 1) {
      file->lock_level = SQLITE_VFS_LOCK_PENDING;
      return SQLITE_BUSY;
    }
    file->lock_level = SQLITE_VFS_LOCK_EXCLUSIVE;
    return SQLITE_OK;
  }
  return SQLITE_IOERR_LOCK;
}

static int file_unlock(sqlite3_file *base, int word) {
  Sqlite_Vfs_File *file = file_of(base);
  Sqlite_Vfs_Slot *slot = file->slot;
  Sqlite_Vfs_Lock_Level wanted;
  if (!lock_level_of_word(word, &wanted))
    return SQLITE_IOERR_UNLOCK;
  switch (wanted) {
  case SQLITE_VFS_LOCK_NONE:
  case SQLITE_VFS_LOCK_SHARED:
    break;
  case SQLITE_VFS_LOCK_RESERVED:
  case SQLITE_VFS_LOCK_PENDING:
  case SQLITE_VFS_LOCK_EXCLUSIVE:
    return SQLITE_IOERR_UNLOCK;
  }
  if (file->lock_level <= wanted)
    return SQLITE_OK;
  if (slot->writer == file)
    slot->writer = 0;
  if (wanted == SQLITE_VFS_LOCK_NONE)
    slot->shared_count--;
  file->lock_level = wanted;
  return SQLITE_OK;
}

static int file_check_reserved_lock(sqlite3_file *base, int *reserved) {
  if (!reserved)
    return SQLITE_IOERR_LOCK;
  *reserved = file_of(base)->slot->writer != 0;
  return SQLITE_OK;
}

static int file_control(sqlite3_file *base, int operation, void *argument) {
  (void)base;
  (void)operation;
  (void)argument;
  return SQLITE_NOTFOUND;
}

static int file_sector_size(sqlite3_file *base) {
  (void)base;
  return SQLITE_VFS_SECTOR_SIZE;
}

static int file_device_characteristics(sqlite3_file *base) {
  (void)base;
  return SQLITE_IOCAP_POWERSAFE_OVERWRITE;
}

// Version 1: no shared memory, so no WAL; no memory map.
static const sqlite3_io_methods file_methods = {
    1,
    file_close,
    file_read,
    file_write,
    file_truncate,
    file_sync,
    file_size,
    file_lock,
    file_unlock,
    file_check_reserved_lock,
    file_control,
    file_sector_size,
    file_device_characteristics,
    0,
    0,
    0,
    0,
    0,
    0,
};

// ---- The methods of the VFS -------------------------------------------------------

static int vfs_open(sqlite3_vfs *vfs, sqlite3_filename name, sqlite3_file *base, int flags, int *out_flags) {
  Sqlite_Vfs_Store *store = store_of(vfs);
  Sqlite_Vfs_File *file = file_of(base);
  // A failed open leaves no methods, so SQLite calls no xClose.
  base->pMethods = 0;
  int read_write = (flags & SQLITE_OPEN_READWRITE) != 0;
  int read_only = (flags & SQLITE_OPEN_READONLY) != 0;
  if (read_write == read_only)
    return SQLITE_CANTOPEN;
  if ((flags & SQLITE_OPEN_CREATE) && !read_write)
    return SQLITE_CANTOPEN;

  char temporary_name[SQLITE_VFS_NAME_LIMIT];
  if (!name) {
    // A temporary file is written: one opened to read only is refused
    // before it takes a name.
    if (!read_write)
      return SQLITE_CANTOPEN;
    snprintf(temporary_name, sizeof temporary_name, SQLITE_VFS_TEMPORARY_PREFIX "%u", store->temporary_count++);
    name = temporary_name;
    flags |= SQLITE_OPEN_CREATE | SQLITE_OPEN_DELETEONCLOSE;
  }
  if (name[0] == 0 || strlen(name) >= SQLITE_VFS_NAME_LIMIT)
    return SQLITE_CANTOPEN;

  Sqlite_Vfs_Slot *slot = slot_named(store, name);
  if (slot && (flags & SQLITE_OPEN_EXCLUSIVE) && (flags & SQLITE_OPEN_CREATE))
    return SQLITE_CANTOPEN;
  if (!slot) {
    if (!(flags & SQLITE_OPEN_CREATE))
      return SQLITE_CANTOPEN;
    slot = free_slot(store);
    if (!slot)
      return SQLITE_CANTOPEN;
    slot_clear(slot);
    strcpy(slot->name, name);
    slot->exists = 1;
  }
  memset(file, 0, sizeof *file);
  file->store = store;
  file->slot = slot;
  file->lock_level = SQLITE_VFS_LOCK_NONE;
  file->read_only = read_only;
  file->delete_on_close = (flags & SQLITE_OPEN_DELETEONCLOSE) != 0;
  slot->open_count++;
  base->pMethods = &file_methods;
  if (out_flags)
    *out_flags = flags;
  return SQLITE_OK;
}

static int vfs_delete(sqlite3_vfs *vfs, const char *name, int sync_directory) {
  (void)sync_directory;
  if (!name)
    return SQLITE_IOERR_DELETE;
  Sqlite_Vfs_Store *store = store_of(vfs);
  Sqlite_Vfs_Slot *slot = slot_named(store, name);
  if (!slot)
    return SQLITE_IOERR_DELETE_NOENT;
  if (slot->open_count > 0 || slot_is_main(store, slot))
    return SQLITE_IOERR_DELETE;
  slot_clear(slot);
  return SQLITE_OK;
}

// EXISTS is true for a file with bytes only, as the VFS of Unix answers: an
// empty journal is no hot journal.
static int vfs_access(sqlite3_vfs *vfs, const char *name, int word, int *result) {
  Sqlite_Vfs_Access access;
  if (!name || !result || !access_of_word(word, &access))
    return SQLITE_IOERR_ACCESS;
  Sqlite_Vfs_Slot *slot = slot_named(store_of(vfs), name);
  switch (access) {
  case SQLITE_VFS_ACCESS_EXISTS:
    *result = slot && slot->size > 0;
    break;
  case SQLITE_VFS_ACCESS_READ_WRITE:
  case SQLITE_VFS_ACCESS_READ:
    *result = slot != 0;
    break;
  }
  return SQLITE_OK;
}

// A name is its own full path: the store has no folders.
static int vfs_full_pathname(sqlite3_vfs *vfs, const char *name, int out_count, char *out) {
  (void)vfs;
  if (!name || !out || out_count <= 0)
    return SQLITE_CANTOPEN;
  size_t length = strlen(name);
  if (length >= (size_t)out_count || length >= SQLITE_VFS_NAME_LIMIT)
    return SQLITE_CANTOPEN;
  memcpy(out, name, length + 1);
  return SQLITE_OK;
}

// The bytes come from the seed that the caller gave: two runs with one seed
// give one database.
static int vfs_randomness(sqlite3_vfs *vfs, int count, char *out) {
  Sqlite_Vfs_Store *store = store_of(vfs);
  if (count < 0 || !out)
    return 0;
  for (int index = 0; index < count; index++) {
    unsigned long long state = store->random_state;
    state ^= state << 13;
    state ^= state >> 7;
    state ^= state << 17;
    store->random_state = state;
    out[index] = (char)(state >> 56);
  }
  return count;
}

// A module reads no clock: it does not sleep, and its time is the start of
// the epoch, 1970-01-01 at 00:00, as a Julian day.
static int vfs_sleep(sqlite3_vfs *vfs, int microseconds) {
  (void)vfs;
  (void)microseconds;
  return 0;
}

static int vfs_current_time(sqlite3_vfs *vfs, double *julian_day) {
  (void)vfs;
  if (!julian_day)
    return SQLITE_ERROR;
  *julian_day = 2440587.5;
  return SQLITE_OK;
}

static int vfs_current_time_milliseconds(sqlite3_vfs *vfs, sqlite3_int64 *julian_milliseconds) {
  (void)vfs;
  if (!julian_milliseconds)
    return SQLITE_ERROR;
  *julian_milliseconds = 210866760000000LL;
  return SQLITE_OK;
}

static int vfs_last_error(sqlite3_vfs *vfs, int count, char *out) {
  (void)vfs;
  if (out && count > 0)
    out[0] = 0;
  return 0;
}

static Sqlite_Vfs_Store *default_store;
static sqlite3_vfs default_vfs;

void sqlite_vfs_bind_default_store(Sqlite_Vfs_Store *store) { default_store = store; }

int sqlite3_os_init(void) {
  if (!default_store)
    return SQLITE_ERROR;
  memset(&default_vfs, 0, sizeof default_vfs);
  default_vfs.iVersion = 2;
  default_vfs.szOsFile = (int)sizeof(Sqlite_Vfs_File);
  default_vfs.mxPathname = SQLITE_VFS_NAME_LIMIT - 1;
  default_vfs.zName = "modus";
  default_vfs.pAppData = default_store;
  default_vfs.xOpen = vfs_open;
  default_vfs.xDelete = vfs_delete;
  default_vfs.xAccess = vfs_access;
  default_vfs.xFullPathname = vfs_full_pathname;
  default_vfs.xRandomness = vfs_randomness;
  default_vfs.xSleep = vfs_sleep;
  default_vfs.xCurrentTime = vfs_current_time;
  default_vfs.xGetLastError = vfs_last_error;
  default_vfs.xCurrentTimeInt64 = vfs_current_time_milliseconds;
  return sqlite3_vfs_register(&default_vfs, 1);
}

int sqlite3_os_end(void) { return SQLITE_OK; }
