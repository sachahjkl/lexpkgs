// The exports of the module of SQLite 3.54.1 (src/md/c_packages.md). One
// session holds one database. The bytes of the database belong to the caller:
// each call lends them as a bytes(change) place, and the VFS unbinds them
// before the call returns, so no pointer to the memory of the caller stays.
// The heap of SQLite and the scratch slots of the VFS (the journal and the
// temporary files) are memory of the module, because a session lives across
// calls.
#include "lexpkgs_glue.h"
#include "sqlite3.h"
#include "sqlite_vfs.h"

// The number of each export in sqlite.manifest, from 1: the operation of its
// error record.
enum Sqlite_Export {
  SQLITE_EXPORT_SESSION_OPEN = 1,
  SQLITE_EXPORT_SESSION_EXECUTE = 2,
  SQLITE_EXPORT_SESSION_DIRTY_RANGES = 3,
  SQLITE_EXPORT_SESSION_MARK_SYNCED = 4,
  SQLITE_EXPORT_SESSION_INFO = 5,
  SQLITE_EXPORT_SESSION_LAST_DIAGNOSTIC = 6,
  SQLITE_EXPORT_SESSION_CLOSE = 7,
};

// Plan value: the heap of one session. 10000 rows in one transaction and a
// VACUUM use less than 2.5 MiB of it.
#define SQLITE_HEAP_CAPACITY (4U * 1024U * 1024U)
// Plan value: the smallest heap that opens a database and runs a query.
#define SQLITE_HEAP_MINIMUM (64U * 1024U)
// Plan value: the scratch memory of one session: a rollback journal of 1 MiB
// and two temporary files of 512 KiB.
#define SQLITE_SCRATCH_CAPACITY (2U * 1024U * 1024U)
#define SQLITE_SCRATCH_SLOTS 3
static const sqlite3_int64 SQLITE_SCRATCH_SLOT_CAPACITIES[SQLITE_SCRATCH_SLOTS] = {
    1024 * 1024,
    512 * 1024,
    512 * 1024,
};
// Inline capacity: the bytes of the diagnostic that a session keeps between
// calls. A longer message of SQLite is cut at a UTF-8 boundary.
#define SQLITE_DIAGNOSTIC_CAPACITY 512U
// Inline capacity: the copy of the SQL text of one call, with its zero.
#define SQLITE_SQL_CAPACITY (64U * 1024U)
// Format property: Column_Row.name holds 64 bytes of UTF-8.
#define SQLITE_COLUMN_NAME_BYTES 64U
// Format property: a page of SQLite is one 4 KiB block of the store of modus.
#define SQLITE_PAGE_BYTES 4096U
// Computed: the bytes of a database whose pages the dirty bitmap tracks.
#define SQLITE_DATABASE_LIMIT ((uint64_t)SQLITE_VFS_TRACKED_PAGE_LIMIT * (uint64_t)SQLITE_VFS_SECTOR_SIZE)
// Format property: Cell_Row.payload_offset and payload_length are u32.
#define SQLITE_PAYLOAD_LIMIT ((uint64_t)UINT32_MAX)

// The seed of the randomness of SQLite when the caller gives 0: one seed
// gives one database, so two runs give the same bytes.
#define SQLITE_DEFAULT_RANDOM_SEED 0x6d6f647573ULL

// The savepoint that makes a call atomic.
#define SQLITE_CALL_SAVEPOINT "SAVEPOINT lexpkgs_call;"
#define SQLITE_CALL_RELEASE "RELEASE SAVEPOINT lexpkgs_call;"
#define SQLITE_CALL_UNDO "ROLLBACK TO SAVEPOINT lexpkgs_call; RELEASE SAVEPOINT lexpkgs_call;"

// enum Value_Kind of sqlite.manifest.
typedef enum Sqlite_Value_Kind {
  SQLITE_VALUE_KIND_NONE = 0,
  SQLITE_VALUE_KIND_NULL = 1,
  SQLITE_VALUE_KIND_INTEGER = 2,
  SQLITE_VALUE_KIND_REAL_BITS = 3,
  SQLITE_VALUE_KIND_TEXT = 4,
  SQLITE_VALUE_KIND_BLOB = 5,
} Sqlite_Value_Kind;

// record Open_Options of sqlite.manifest.
typedef struct Sqlite_Open_Options {
  uint8_t fresh;     // 1: clear the bytes and make a new database.
  uint8_t read_only; // 1: refuse each write.
  uint8_t reserved[2];
  uint32_t page_size;      // 0 or 4096.
  uint64_t random_seed;    // 0: SQLITE_DEFAULT_RANDOM_SEED.
  uint64_t database_bytes; // The bytes of the database at the start of the place; 0 when fresh.
  uint32_t heap_bytes;     // 0: SQLITE_HEAP_CAPACITY.
  uint32_t reserved_2;
} Sqlite_Open_Options;
_Static_assert(sizeof(Sqlite_Open_Options) == 32U, "Sqlite_Open_Options size");
_Static_assert(offsetof(Sqlite_Open_Options, page_size) == 4U, "Open_Options.page_size");
_Static_assert(offsetof(Sqlite_Open_Options, random_seed) == 8U, "Open_Options.random_seed");
_Static_assert(offsetof(Sqlite_Open_Options, database_bytes) == 16U, "Open_Options.database_bytes");
_Static_assert(offsetof(Sqlite_Open_Options, heap_bytes) == 24U, "Open_Options.heap_bytes");

// record Session_Info of sqlite.manifest.
typedef struct Sqlite_Session_Info {
  int64_t version_number;
  uint64_t database_bytes;
  uint64_t dirty_pages;
  uint32_t page_size;
  uint8_t open;
  uint8_t read_only;
  uint8_t reserved[2];
} Sqlite_Session_Info;
_Static_assert(sizeof(Sqlite_Session_Info) == 32U, "Sqlite_Session_Info size");
_Static_assert(offsetof(Sqlite_Session_Info, page_size) == 24U, "Session_Info.page_size");
_Static_assert(offsetof(Sqlite_Session_Info, open) == 28U, "Session_Info.open");
_Static_assert(offsetof(Sqlite_Session_Info, read_only) == 29U, "Session_Info.read_only");

// record Column_Row of sqlite.manifest. A name longer than the field is cut
// at a UTF-8 boundary, and name_truncated tells it.
typedef struct Sqlite_Column_Row {
  uint32_t column_index;
  uint8_t declared_kind; // A Sqlite_Value_Kind.
  uint8_t name_length;
  uint8_t name_truncated;
  uint8_t reserved;
  uint8_t name[SQLITE_COLUMN_NAME_BYTES];
} Sqlite_Column_Row;
_Static_assert(sizeof(Sqlite_Column_Row) == 72U, "Sqlite_Column_Row size");
_Static_assert(offsetof(Sqlite_Column_Row, name) == 8U, "Column_Row.name");

// record Cell_Row of sqlite.manifest. integer_or_bits holds the integer, the
// bits of the real, or the bytes of a text or a blob; payload_offset counts
// from the payload count on entry of the call.
typedef struct Sqlite_Cell_Row {
  uint32_t row_index;
  uint32_t column_index;
  uint8_t value_kind; // A Sqlite_Value_Kind.
  uint8_t reserved[7];
  int64_t integer_or_bits;
  uint32_t payload_offset;
  uint32_t payload_length;
} Sqlite_Cell_Row;
_Static_assert(sizeof(Sqlite_Cell_Row) == 32U, "Sqlite_Cell_Row size");
_Static_assert(offsetof(Sqlite_Cell_Row, value_kind) == 8U, "Cell_Row.value_kind");
_Static_assert(offsetof(Sqlite_Cell_Row, integer_or_bits) == 16U, "Cell_Row.integer_or_bits");
_Static_assert(offsetof(Sqlite_Cell_Row, payload_offset) == 24U, "Cell_Row.payload_offset");

// record Query_Summary of sqlite.manifest.
typedef struct Sqlite_Query_Summary {
  uint32_t column_count;
  uint32_t row_count;
  int64_t changes;
  uint64_t dirty_pages;
  uint64_t database_bytes;
  uint8_t has_rows;
  uint8_t reserved[7];
} Sqlite_Query_Summary;
_Static_assert(sizeof(Sqlite_Query_Summary) == 40U, "Sqlite_Query_Summary size");
_Static_assert(offsetof(Sqlite_Query_Summary, database_bytes) == 24U, "Query_Summary.database_bytes");
_Static_assert(offsetof(Sqlite_Query_Summary, has_rows) == 32U, "Query_Summary.has_rows");

// record Dirty_Range_Row of sqlite.manifest.
typedef Sqlite_Vfs_Dirty_Range Sqlite_Dirty_Range_Row;
_Static_assert(sizeof(Sqlite_Dirty_Range_Row) == 16U, "Sqlite_Dirty_Range_Row size");

static unsigned char session_heap[SQLITE_HEAP_CAPACITY];
static unsigned char session_scratch[SQLITE_SCRATCH_CAPACITY];
static unsigned char session_dirty_bitmap[SQLITE_VFS_DIRTY_BITMAP_BYTES];
static char session_sql[SQLITE_SQL_CAPACITY + 1U];
static char session_diagnostic[SQLITE_DIAGNOSTIC_CAPACITY];
static uint32_t session_diagnostic_length;

static Sqlite_Vfs_Store session_store;
static sqlite3 *session_database;
static uint8_t session_read_only;
static uint32_t session_heap_bytes;

// ---- Refusals -------------------------------------------------------------------

static Modus_Answer refuse_place(Modus_Error_Record *error, int64_t operation, int64_t argument, Glue_Place place) {
  return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_BAD_ADDRESS,
                     MODUS_ERROR_UNIT_BYTES, argument, (int64_t)place.capacity, 0, 0);
}

static Modus_Answer refuse_closed(Modus_Error_Record *error, int64_t operation) {
  return glue_refuse(error, MODUS_CALL_OUTCOME_WRONG_STATE, operation, MODUS_ERROR_KIND_STATE, MODUS_ERROR_UNIT_NONE,
                     0, 0, 0, 0);
}

static Modus_Answer refuse_too_small(Modus_Error_Record *error, int64_t operation, int64_t argument,
                                     Modus_Error_Unit unit, uint64_t room, uint64_t needed) {
  return glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation, MODUS_ERROR_KIND_TOO_SMALL,
                     unit, argument, (int64_t)room, (int64_t)needed, 0);
}

// The refusal of a result code of SQLite. database_argument names the place
// of the database, so a database too small for its growth names it.
static Modus_Answer refuse_code(Modus_Error_Record *error, Modus_Call_Outcome partial_outcome, int64_t operation,
                                int code, int64_t argument, int64_t value, int64_t limit, int64_t database_argument) {
  Modus_Call_Outcome outcome;
  Modus_Error_Kind kind;
  Modus_Error_Unit unit = MODUS_ERROR_UNIT_NONE;
  switch (code & 0xFF) {
  case SQLITE_NOMEM:
    outcome = MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED;
    kind = MODUS_ERROR_KIND_FULL;
    unit = MODUS_ERROR_UNIT_BYTES;
    // The heap of the session: no argument names it.
    argument = 0;
    value = (int64_t)session_heap_bytes;
    limit = 0;
    break;
  case SQLITE_FULL: {
    outcome = MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED;
    kind = MODUS_ERROR_KIND_FULL;
    unit = MODUS_ERROR_UNIT_BYTES;
    int slot = session_store.full_slot;
    argument = slot == SQLITE_VFS_MAIN_SLOT ? database_argument : 0;
    value = slot >= 0 ? (int64_t)session_store.slots[slot].capacity : 0;
    limit = 0;
    break;
  }
  case SQLITE_CORRUPT:
  case SQLITE_NOTADB:
  case SQLITE_IOERR:
    outcome = MODUS_CALL_OUTCOME_DATA_DAMAGED;
    kind = MODUS_ERROR_KIND_DAMAGED;
    unit = MODUS_ERROR_UNIT_BYTES;
    argument = database_argument;
    value = 0;
    limit = 0;
    break;
  case SQLITE_READONLY:
    outcome = MODUS_CALL_OUTCOME_GRANT_OR_RIGHT_MISSING;
    kind = MODUS_ERROR_KIND_NO_GRANT;
    unit = MODUS_ERROR_UNIT_CHANGES;
    break;
  case SQLITE_TOOBIG:
    outcome = MODUS_CALL_OUTCOME_ARGUMENT_REFUSED;
    kind = MODUS_ERROR_KIND_TOO_LONG;
    unit = MODUS_ERROR_UNIT_BYTES;
    break;
  case SQLITE_CONSTRAINT:
    outcome = MODUS_CALL_OUTCOME_ARGUMENT_REFUSED;
    kind = MODUS_ERROR_KIND_REFUSED;
    break;
  case SQLITE_BUSY:
  case SQLITE_LOCKED:
    outcome = MODUS_CALL_OUTCOME_CALLEE_BUSY;
    kind = MODUS_ERROR_KIND_BUSY;
    break;
  case SQLITE_MISUSE:
    outcome = MODUS_CALL_OUTCOME_WRONG_STATE;
    kind = MODUS_ERROR_KIND_STATE;
    break;
  default:
    outcome = MODUS_CALL_OUTCOME_ARGUMENT_REFUSED;
    kind = MODUS_ERROR_KIND_BAD_VALUE;
    break;
  }
  if (partial_outcome != MODUS_CALL_OUTCOME_SUCCEEDED)
    outcome = partial_outcome;
  return glue_refuse(error, outcome, operation, kind, unit, argument, value, limit, (int64_t)code);
}

// ---- Text helpers ------------------------------------------------------------------

// The longest prefix of at most max_bytes that does not cut a UTF-8 sequence.
static size_t utf8_prefix_length(const uint8_t *bytes, size_t length, size_t max_bytes) {
  if (length <= max_bytes)
    return length;
  size_t cut = max_bytes;
  while (cut > 0 && (bytes[cut] & 0xC0U) == 0x80U)
    cut--;
  return cut;
}

static void diagnostic_set(const char *message) {
  if (!message) {
    session_diagnostic_length = 0;
    return;
  }
  size_t keep = utf8_prefix_length((const uint8_t *)message, strlen(message), SQLITE_DIAGNOSTIC_CAPACITY);
  memcpy(session_diagnostic, message, keep);
  session_diagnostic_length = (uint32_t)keep;
}

// Writes the diagnostic when the whole text fits, and nothing otherwise: a
// part of a diagnostic reads as another diagnostic.
static void diagnostic_write(Glue_Place *place_pointer, Glue_Place place) {
  if (session_diagnostic_length == 0 || !place_pointer || place.address == 0)
    return;
  if (glue_append_room(place) < session_diagnostic_length)
    return;
  memcpy(glue_append_at(place), session_diagnostic, session_diagnostic_length);
  glue_append_count(place_pointer, place, session_diagnostic_length);
}

static char ascii_upper(char letter) { return letter >= 'a' && letter <= 'z' ? (char)(letter - ('a' - 'A')) : letter; }

static int ascii_contains_ignoring_case(const char *haystack, const char *needle) {
  size_t needle_length = strlen(needle);
  for (const char *start = haystack; *start; start++) {
    size_t index = 0;
    while (index < needle_length && start[index] && ascii_upper(start[index]) == ascii_upper(needle[index]))
      index++;
    if (index == needle_length)
      return 1;
  }
  return 0;
}

// The affinity rules of SQLite (section 3.1 of datatype3.html), in their order.
static Sqlite_Value_Kind declared_kind_of(const char *declared_type) {
  if (!declared_type || !declared_type[0])
    return SQLITE_VALUE_KIND_NONE;
  if (ascii_contains_ignoring_case(declared_type, "INT"))
    return SQLITE_VALUE_KIND_INTEGER;
  if (ascii_contains_ignoring_case(declared_type, "CHAR") || ascii_contains_ignoring_case(declared_type, "CLOB") ||
      ascii_contains_ignoring_case(declared_type, "TEXT"))
    return SQLITE_VALUE_KIND_TEXT;
  if (ascii_contains_ignoring_case(declared_type, "BLOB"))
    return SQLITE_VALUE_KIND_BLOB;
  if (ascii_contains_ignoring_case(declared_type, "REAL") || ascii_contains_ignoring_case(declared_type, "FLOA") ||
      ascii_contains_ignoring_case(declared_type, "DOUB"))
    return SQLITE_VALUE_KIND_REAL_BITS;
  return SQLITE_VALUE_KIND_NONE;
}

static const char *skip_space_and_comments(const char *text) {
  while (*text) {
    if (*text == ' ' || *text == '\t' || *text == '\n' || *text == '\r' || *text == '\f' || *text == '\v') {
      text++;
    } else if (text[0] == '-' && text[1] == '-') {
      text += 2;
      while (*text && *text != '\n')
        text++;
    } else if (text[0] == '/' && text[1] == '*') {
      text += 2;
      while (*text && !(text[0] == '*' && text[1] == '/'))
        text++;
      if (*text)
        text += 2;
    } else {
      break;
    }
  }
  return text;
}

static int starts_with_keyword(const char *text, const char *keyword) {
  size_t length = strlen(keyword);
  for (size_t index = 0; index < length; index++)
    if (!text[index] || ascii_upper(text[index]) != keyword[index])
      return 0;
  char after = text[length];
  return !((after >= 'A' && after <= 'Z') || (after >= 'a' && after <= 'z') || (after >= '0' && after <= '9') ||
           after == '_');
}

// A statement that ends or opens a transaction, or that SQLite refuses inside
// one: a savepoint of the glue around it would change what it does.
static int statement_controls_transaction(const char *text) {
  return starts_with_keyword(text, "BEGIN") || starts_with_keyword(text, "COMMIT") ||
         starts_with_keyword(text, "END") || starts_with_keyword(text, "ROLLBACK") ||
         starts_with_keyword(text, "SAVEPOINT") || starts_with_keyword(text, "RELEASE") ||
         starts_with_keyword(text, "VACUUM") || starts_with_keyword(text, "PRAGMA") ||
         starts_with_keyword(text, "ATTACH") || starts_with_keyword(text, "DETACH");
}

// 1 when no statement of the text controls a transaction: the glue then runs
// the whole text inside one savepoint, so a failure changes nothing.
static int text_takes_savepoint(const char *text) {
  const char *cursor = skip_space_and_comments(text);
  if (statement_controls_transaction(cursor))
    return 0;
  char quote = 0;
  for (; *cursor; cursor++) {
    if (quote) {
      if (*cursor == quote) {
        if (cursor[1] == quote)
          cursor++;
        else
          quote = 0;
      }
    } else if (*cursor == '\'' || *cursor == '"' || *cursor == '\x60') {
      quote = *cursor;
    } else if (*cursor == '[') {
      quote = ']';
    } else if (cursor[0] == '-' && cursor[1] == '-') {
      while (cursor[1] && cursor[1] != '\n')
        cursor++;
    } else if (cursor[0] == '/' && cursor[1] == '*') {
      cursor += 2;
      while (*cursor && !(cursor[0] == '*' && cursor[1] == '/'))
        cursor++;
      if (!*cursor)
        break;
      cursor++;
    } else if (*cursor == ';') {
      if (statement_controls_transaction(skip_space_and_comments(cursor + 1)))
        return 0;
    }
  }
  return 1;
}

// ---- The session ----------------------------------------------------------------

static void session_info_fill(Sqlite_Session_Info *info) {
  memset(info, 0, sizeof *info);
  info->version_number = (int64_t)sqlite3_libversion_number();
  if (session_database) {
    info->database_bytes = (uint64_t)session_store.slots[SQLITE_VFS_MAIN_SLOT].size;
    info->dirty_pages = (uint64_t)sqlite_vfs_dirty_page_count(&session_store);
    info->page_size = SQLITE_PAGE_BYTES;
    info->open = 1U;
    info->read_only = session_read_only;
  }
}

static void session_info_append(Glue_Place *info_pointer, Glue_Place info) {
  session_info_fill((Sqlite_Session_Info *)(uintptr_t)info.address + info.count);
  glue_append_count(info_pointer, info, 1);
}

static void session_end(void) {
  if (session_database) {
    sqlite3_close(session_database);
    session_database = 0;
  }
  sqlite3_shutdown();
  sqlite_vfs_bind_main(&session_store, 0, 0);
  session_read_only = 0;
  session_heap_bytes = 0;
}

// The checks of the database place of a call on an open session: it holds the
// whole database, and the dirty bitmap covers it.
static Modus_Answer database_check(Modus_Error_Record *error, int64_t operation, int64_t argument,
                                   Glue_Place database) {
  if (!glue_place_valid(database))
    return refuse_place(error, operation, argument, database);
  uint64_t size = (uint64_t)session_store.slots[SQLITE_VFS_MAIN_SLOT].size;
  if (database.count < size)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_TOO_SMALL,
                       MODUS_ERROR_UNIT_BYTES, argument, (int64_t)database.count, (int64_t)size, 0);
  if (database.count > SQLITE_DATABASE_LIMIT)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_TOO_LONG,
                       MODUS_ERROR_UNIT_BYTES, argument, (int64_t)database.count, (int64_t)SQLITE_DATABASE_LIMIT, 0);
  return glue_success(0);
}

// ---- Exports ------------------------------------------------------------------------

Modus_Answer sqlite_session_open(const Sqlite_Open_Options *options_pointer, Glue_Place *database_place,
                                 Glue_Place *info_place, Modus_Error_Record *error) {
  const int64_t operation = SQLITE_EXPORT_SESSION_OPEN;
  diagnostic_set(0);
  if (session_database)
    return refuse_closed(error, operation);
  if (!options_pointer)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_BAD_ADDRESS,
                       MODUS_ERROR_UNIT_BYTES, 1, 0, 0, 0);
  // The caller can change the record while the export runs: read it once.
  Sqlite_Open_Options options;
  memcpy(&options, (const void *)options_pointer, sizeof options);
  Glue_Place database = glue_place_read(database_place);
  Glue_Place info = glue_place_read(info_place);

  if (options.fresh > 1U)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_BAD_VALUE,
                       MODUS_ERROR_UNIT_NONE, 1, (int64_t)options.fresh, 1, 0);
  if (options.read_only > 1U)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_BAD_VALUE,
                       MODUS_ERROR_UNIT_NONE, 1, (int64_t)options.read_only, 1, 0);
  // A fresh database is written at once, so it cannot be read only.
  if (options.fresh && options.read_only)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_BAD_VALUE,
                       MODUS_ERROR_UNIT_NONE, 1, 1, 0, 0);
  uint32_t page_size = options.page_size == 0U ? SQLITE_PAGE_BYTES : options.page_size;
  if (page_size % SQLITE_PAGE_BYTES != 0U)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_NOT_MULTIPLE,
                       MODUS_ERROR_UNIT_BYTES, 1, (int64_t)page_size, (int64_t)SQLITE_PAGE_BYTES, 0);
  if (page_size != SQLITE_PAGE_BYTES)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_OUT_OF_RANGE,
                       MODUS_ERROR_UNIT_BYTES, 1, (int64_t)page_size, (int64_t)SQLITE_PAGE_BYTES, 0);
  uint32_t heap_bytes = options.heap_bytes == 0U ? SQLITE_HEAP_CAPACITY : options.heap_bytes;
  if (heap_bytes < SQLITE_HEAP_MINIMUM)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_TOO_SMALL,
                       MODUS_ERROR_UNIT_BYTES, 1, (int64_t)heap_bytes, (int64_t)SQLITE_HEAP_MINIMUM, 0);
  if (heap_bytes > SQLITE_HEAP_CAPACITY)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_TOO_LONG,
                       MODUS_ERROR_UNIT_BYTES, 1, (int64_t)heap_bytes, (int64_t)SQLITE_HEAP_CAPACITY, 0);
  if (!glue_place_valid(database))
    return refuse_place(error, operation, 2, database);
  if (database.count > SQLITE_DATABASE_LIMIT)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_TOO_LONG,
                       MODUS_ERROR_UNIT_BYTES, 2, (int64_t)database.count, (int64_t)SQLITE_DATABASE_LIMIT, 0);
  // A writable database needs room for its first page.
  if (!options.read_only && database.count < SQLITE_PAGE_BYTES)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_TOO_SMALL,
                       MODUS_ERROR_UNIT_BYTES, 2, (int64_t)database.count, (int64_t)SQLITE_PAGE_BYTES, 0);
  if (options.fresh && options.database_bytes != 0ULL)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_BAD_VALUE,
                       MODUS_ERROR_UNIT_BYTES, 1, (int64_t)options.database_bytes, 0, 0);
  if (options.database_bytes > database.count)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_OUT_OF_RANGE,
                       MODUS_ERROR_UNIT_BYTES, 1, (int64_t)options.database_bytes, (int64_t)database.count, 0);
  if (!glue_place_valid(info))
    return refuse_place(error, operation, 3, info);
  if (glue_append_room(info) < 1)
    return refuse_too_small(error, operation, 3, MODUS_ERROR_UNIT_RECORDS, 0, 1);

  unsigned char *database_bytes = (unsigned char *)(uintptr_t)database.address;
  if (options.fresh && database.count > 0)
    memset(database_bytes, 0, (size_t)database.count);
  memset(session_heap, 0, (size_t)heap_bytes);
  memset(session_scratch, 0, sizeof session_scratch);

  uint64_t seed = options.random_seed ? options.random_seed : SQLITE_DEFAULT_RANDOM_SEED;
  int code = sqlite_vfs_store_init(&session_store, (sqlite3_int64)options.database_bytes, session_scratch,
                                   (sqlite3_int64)sizeof session_scratch, SQLITE_SCRATCH_SLOT_CAPACITIES,
                                   SQLITE_SCRATCH_SLOTS, session_dirty_bitmap, SQLITE_VFS_TRACKED_PAGE_LIMIT, seed);
  if (code != SQLITE_OK)
    return refuse_code(error, MODUS_CALL_OUTCOME_SUCCEEDED, operation, code, 0, 0, 0, 2);
  sqlite_vfs_bind_main(&session_store, database_bytes, (sqlite3_int64)database.count);
  sqlite_vfs_bind_default_store(&session_store);
  session_heap_bytes = heap_bytes;

  // The minimum allocation of 64 bytes keeps the lists of memsys5 short.
  code = sqlite3_config(SQLITE_CONFIG_HEAP, (void *)session_heap, (int)heap_bytes, 64);
  if (code == SQLITE_OK)
    code = sqlite3_initialize();
  if (code != SQLITE_OK) {
    session_end();
    return refuse_code(error, MODUS_CALL_OUTCOME_SUCCEEDED, operation, code, 0, 0, 0, 2);
  }

  int open_flags = options.read_only ? SQLITE_OPEN_READONLY : (SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE);
  code = sqlite3_open_v2("main.db", &session_database, open_flags, 0);
  if (code == SQLITE_OK && !options.read_only) {
    // The rollback journal lives in a scratch slot: the store has no WAL.
    code = sqlite3_exec(session_database,
                        options.fresh ? "PRAGMA page_size = 4096; PRAGMA journal_mode = DELETE;"
                                      : "PRAGMA journal_mode = DELETE;",
                        0, 0, 0);
  }
  // An existing database is read at once, so damaged bytes are refused here
  // and not at the first query.
  if (code == SQLITE_OK && !options.fresh && options.database_bytes > 0ULL)
    code = sqlite3_exec(session_database, "SELECT count(*) FROM sqlite_schema;", 0, 0, 0);
  if (code != SQLITE_OK) {
    int extended = session_database ? sqlite3_extended_errcode(session_database) : code;
    diagnostic_set(session_database ? sqlite3_errmsg(session_database) : sqlite3_errstr(code));
    session_end();
    return refuse_code(error, MODUS_CALL_OUTCOME_SUCCEEDED, operation, extended, 2, 0, 0, 2);
  }
  // Opening an existing database writes no page that the caller must commit.
  if (!options.fresh)
    sqlite_vfs_clear_dirty(&session_store);
  session_read_only = options.read_only;

  session_info_append(info_place, info);
  sqlite_vfs_bind_main(&session_store, 0, 0);
  return glue_success(0);
}

// The state of one call of sqlite_session_execute that its failure reads.
typedef struct Sqlite_Call {
  int savepoint;       // The text runs inside the savepoint of the glue.
  int started_outside; // No transaction was open when the call started.
  int wrote;           // A statement of the call changed the database.
  int committed;       // A change of the call is committed and stays.
} Sqlite_Call;

// Undoes what the call did, when it can. Gives the outcome of a failure that
// left a committed change, or SUCCEEDED when nothing of the call stays.
static Modus_Call_Outcome call_undo(const Sqlite_Call *call) {
  if (call->savepoint) {
    sqlite3_exec(session_database, SQLITE_CALL_UNDO, 0, 0, 0);
  } else if (call->started_outside && !sqlite3_get_autocommit(session_database)) {
    // A transaction that the text opened and did not end.
    sqlite3_exec(session_database, "ROLLBACK;", 0, 0, 0);
  }
  return call->committed ? MODUS_CALL_OUTCOME_STOPPED_AFTER_A_PARTIAL_CHANGE : MODUS_CALL_OUTCOME_SUCCEEDED;
}

// The failure of a call after its SQL started: the diagnostic, the undo and
// the refusal. The caller takes the message of SQLite first, because the undo
// replaces it.
static Modus_Answer call_fail(Modus_Error_Record *error, const Sqlite_Call *call, int code, int64_t sql_offset,
                              uint64_t sql_count, Glue_Place *diagnostic_place, Glue_Place diagnostic) {
  diagnostic_write(diagnostic_place, diagnostic);
  Modus_Call_Outcome partial = call_undo(call);
  // The refusal reads the capacity of a full slot before the unbind.
  Modus_Answer answer =
      refuse_code(error, partial, SQLITE_EXPORT_SESSION_EXECUTE, code, 1, sql_offset, (int64_t)sql_count, 2);
  sqlite_vfs_bind_main(&session_store, 0, 0);
  return answer;
}

// The bytes that a cell adds to the payload.
static uint64_t cell_payload_bytes(sqlite3_stmt *statement, int column) {
  int type = sqlite3_column_type(statement, column);
  if (type == SQLITE_TEXT)
    sqlite3_column_text(statement, column);
  else if (type == SQLITE_BLOB)
    sqlite3_column_blob(statement, column);
  else
    return 0;
  int bytes = sqlite3_column_bytes(statement, column);
  return bytes > 0 ? (uint64_t)bytes : 0;
}

static void cell_write(Sqlite_Cell_Row *cell, sqlite3_stmt *statement, int column, uint32_t row_index,
                       uint8_t *payload_at, uint64_t *payload_used) {
  memset(cell, 0, sizeof *cell);
  cell->row_index = row_index;
  cell->column_index = (uint32_t)column;
  int type = sqlite3_column_type(statement, column);
  switch (type) {
  case SQLITE_INTEGER:
    cell->value_kind = SQLITE_VALUE_KIND_INTEGER;
    cell->integer_or_bits = sqlite3_column_int64(statement, column);
    break;
  case SQLITE_FLOAT: {
    cell->value_kind = SQLITE_VALUE_KIND_REAL_BITS;
    double value = sqlite3_column_double(statement, column);
    memcpy(&cell->integer_or_bits, &value, sizeof value);
    break;
  }
  case SQLITE_TEXT:
  case SQLITE_BLOB: {
    cell->value_kind = type == SQLITE_TEXT ? SQLITE_VALUE_KIND_TEXT : SQLITE_VALUE_KIND_BLOB;
    const void *bytes = type == SQLITE_TEXT ? (const void *)sqlite3_column_text(statement, column)
                                            : sqlite3_column_blob(statement, column);
    int count = sqlite3_column_bytes(statement, column);
    uint64_t length = count > 0 ? (uint64_t)count : 0;
    cell->integer_or_bits = (int64_t)length;
    cell->payload_offset = (uint32_t)*payload_used;
    cell->payload_length = (uint32_t)length;
    if (length > 0)
      memcpy(payload_at + *payload_used, bytes, (size_t)length);
    *payload_used += length;
    break;
  }
  default:
    cell->value_kind = SQLITE_VALUE_KIND_NULL;
    break;
  }
}

Modus_Answer sqlite_session_execute(const Glue_Text *sql_pointer, Glue_Place *database_place,
                                    Glue_Place *columns_place, Glue_Place *cells_place, Glue_Place *payload_place,
                                    Glue_Place *diagnostic_place, Glue_Place *summary_place,
                                    Modus_Error_Record *error) {
  const int64_t operation = SQLITE_EXPORT_SESSION_EXECUTE;
  diagnostic_set(0);
  if (!session_database)
    return refuse_closed(error, operation);
  Glue_Text sql = glue_text_read(sql_pointer);
  Glue_Place database = glue_place_read(database_place);
  Glue_Place columns = glue_place_read(columns_place);
  Glue_Place cells = glue_place_read(cells_place);
  Glue_Place payload = glue_place_read(payload_place);
  Glue_Place diagnostic = glue_place_read(diagnostic_place);
  Glue_Place summary = glue_place_read(summary_place);

  if (!sql.address && sql.count > 0)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_BAD_ADDRESS,
                       MODUS_ERROR_UNIT_BYTES, 1, (int64_t)sql.count, 0, 0);
  if (sql.count == 0)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_EMPTY,
                       MODUS_ERROR_UNIT_BYTES, 1, 0, 0, 0);
  if (sql.count > SQLITE_SQL_CAPACITY)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_TOO_LONG,
                       MODUS_ERROR_UNIT_BYTES, 1, (int64_t)sql.count, (int64_t)SQLITE_SQL_CAPACITY, 0);
  Modus_Answer checked = database_check(error, operation, 2, database);
  if (checked.outcome != MODUS_CALL_OUTCOME_SUCCEEDED)
    return checked;
  if (!glue_place_valid(columns))
    return refuse_place(error, operation, 3, columns);
  if (!glue_place_valid(cells))
    return refuse_place(error, operation, 4, cells);
  if (!glue_place_valid(payload))
    return refuse_place(error, operation, 5, payload);
  if (!glue_place_valid(diagnostic))
    return refuse_place(error, operation, 6, diagnostic);
  if (!glue_place_valid(summary))
    return refuse_place(error, operation, 7, summary);
  if (glue_append_room(summary) < 1)
    return refuse_too_small(error, operation, 7, MODUS_ERROR_UNIT_RECORDS, 0, 1);

  // The copy protects the text from a change by the caller during the call,
  // and a zero byte inside it would end the text early for SQLite.
  memcpy(session_sql, sql.address, (size_t)sql.count);
  session_sql[sql.count] = 0;
  for (uint64_t index = 0; index < sql.count; index++) {
    if (session_sql[index] == 0)
      return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_BAD_VALUE,
                         MODUS_ERROR_UNIT_BYTES, 1, (int64_t)index, (int64_t)sql.count, 0);
  }

  sqlite_vfs_bind_main(&session_store, (unsigned char *)(uintptr_t)database.address, (sqlite3_int64)database.count);
  session_store.full_slot = -1;

  uint64_t column_room = glue_append_room(columns);
  uint64_t cell_room = glue_append_room(cells);
  uint64_t payload_room = glue_append_room(payload);
  if (payload_room > SQLITE_PAYLOAD_LIMIT)
    payload_room = SQLITE_PAYLOAD_LIMIT;
  Sqlite_Column_Row *column_rows = (Sqlite_Column_Row *)(uintptr_t)columns.address + columns.count;
  Sqlite_Cell_Row *cell_rows = (Sqlite_Cell_Row *)(uintptr_t)cells.address + cells.count;
  uint8_t *payload_at = glue_append_at(payload);

  // The answer of the last statement that gives rows: the records it needs,
  // and whether they fit the places.
  uint64_t columns_needed = 0, cells_needed = 0, payload_needed = 0;
  uint64_t payload_used = 0;
  int fits = 1;
  Sqlite_Query_Summary result;
  memset(&result, 0, sizeof result);

  Sqlite_Call call = {0, sqlite3_get_autocommit(session_database) != 0, 0, 0};
  if (!session_read_only && call.started_outside && text_takes_savepoint(session_sql)) {
    if (sqlite3_exec(session_database, SQLITE_CALL_SAVEPOINT, 0, 0, 0) != SQLITE_OK) {
      diagnostic_set(sqlite3_errmsg(session_database));
      return call_fail(error, &call, sqlite3_extended_errcode(session_database), 0, sql.count, diagnostic_place,
                       diagnostic);
    }
    call.savepoint = 1;
  }

  int statement_count = 0;
  const char *rest = session_sql;
  while (*rest) {
    sqlite3_stmt *statement = 0;
    const char *next = 0;
    int code = sqlite3_prepare_v2(session_database, rest, -1, &statement, &next);
    if (code != SQLITE_OK) {
      int offset = sqlite3_error_offset(session_database);
      diagnostic_set(sqlite3_errmsg(session_database));
      return call_fail(error, &call, sqlite3_extended_errcode(session_database),
                       offset >= 0 ? (int64_t)(rest - session_sql) + offset : -1, sql.count, diagnostic_place,
                       diagnostic);
    }
    const char *statement_start = rest;
    rest = next ? next : rest + strlen(rest);
    if (!statement)
      continue;
    statement_count++;

    int column_count = sqlite3_column_count(statement);
    if (column_count > 0) {
      // A later statement that gives rows replaces the answer of an earlier one.
      columns_needed = (uint64_t)column_count;
      cells_needed = 0;
      payload_needed = 0;
      payload_used = 0;
      fits = columns_needed <= column_room;
      result.column_count = (uint32_t)column_count;
      result.row_count = 0;
      result.has_rows = 1;
      for (int column = 0; fits && column < column_count; column++) {
        Sqlite_Column_Row *row = &column_rows[column];
        memset(row, 0, sizeof *row);
        row->column_index = (uint32_t)column;
        row->declared_kind = declared_kind_of(sqlite3_column_decltype(statement, column));
        const char *name = sqlite3_column_name(statement, column);
        if (name) {
          size_t length = strlen(name);
          size_t kept = utf8_prefix_length((const uint8_t *)name, length, SQLITE_COLUMN_NAME_BYTES);
          memcpy(row->name, name, kept);
          row->name_length = (uint8_t)kept;
          row->name_truncated = kept < length;
        }
      }
    }
    while ((code = sqlite3_step(statement)) == SQLITE_ROW) {
      uint64_t row_payload = 0;
      for (int column = 0; column < column_count; column++)
        row_payload += cell_payload_bytes(statement, column);
      cells_needed += (uint64_t)column_count;
      payload_needed += row_payload;
      // When the answer does not fit, the statement still runs to its end:
      // the refusal names the records and the bytes that the answer needs.
      fits = fits && cells_needed <= cell_room && payload_needed <= payload_room;
      if (fits) {
        Sqlite_Cell_Row *row_cells = &cell_rows[cells_needed - (uint64_t)column_count];
        for (int column = 0; column < column_count; column++)
          cell_write(&row_cells[column], statement, column, result.row_count, payload_at, &payload_used);
      }
      result.row_count++;
    }
    if (code != SQLITE_DONE) {
      int extended = sqlite3_extended_errcode(session_database);
      diagnostic_set(sqlite3_errmsg(session_database));
      // The undo needs no statement of the call in progress.
      sqlite3_finalize(statement);
      return call_fail(error, &call, extended, (int64_t)(statement_start - session_sql), sql.count,
                       diagnostic_place, diagnostic);
    }
    if (!sqlite3_stmt_readonly(statement)) {
      call.wrote = 1;
      result.changes = sqlite3_changes64(session_database);
    } else if (starts_with_keyword(skip_space_and_comments(statement_start), "ROLLBACK") &&
               sqlite3_get_autocommit(session_database)) {
      // A rollback of the whole transaction leaves no change of the call.
      call.wrote = 0;
    }
    if (call.wrote && !call.savepoint && sqlite3_get_autocommit(session_database))
      call.committed = 1;
    sqlite3_finalize(statement);
  }

  if (statement_count == 0) {
    call_undo(&call);
    sqlite_vfs_bind_main(&session_store, 0, 0);
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_EMPTY,
                       MODUS_ERROR_UNIT_BYTES, 1, 0, 0, 0);
  }
  if (!fits) {
    Modus_Call_Outcome partial = call_undo(&call);
    sqlite_vfs_bind_main(&session_store, 0, 0);
    Modus_Answer answer;
    if (columns_needed > column_room)
      answer = refuse_too_small(error, operation, 3, MODUS_ERROR_UNIT_RECORDS, column_room, columns_needed);
    else if (cells_needed > cell_room)
      answer = refuse_too_small(error, operation, 4, MODUS_ERROR_UNIT_RECORDS, cell_room, cells_needed);
    else
      answer = refuse_too_small(error, operation, 5, MODUS_ERROR_UNIT_BYTES, payload_room, payload_needed);
    if (partial != MODUS_CALL_OUTCOME_SUCCEEDED)
      answer.outcome = partial;
    return answer;
  }
  if (call.savepoint && sqlite3_exec(session_database, SQLITE_CALL_RELEASE, 0, 0, 0) != SQLITE_OK) {
    int extended = sqlite3_extended_errcode(session_database);
    diagnostic_set(sqlite3_errmsg(session_database));
    return call_fail(error, &call, extended, 0, sql.count, diagnostic_place, diagnostic);
  }

  result.dirty_pages = (uint64_t)sqlite_vfs_dirty_page_count(&session_store);
  result.database_bytes = (uint64_t)session_store.slots[SQLITE_VFS_MAIN_SLOT].size;
  if (result.has_rows) {
    glue_append_count(columns_place, columns, columns_needed);
    glue_append_count(cells_place, cells, cells_needed);
    glue_append_count(payload_place, payload, payload_needed);
  }
  ((Sqlite_Query_Summary *)(uintptr_t)summary.address)[summary.count] = result;
  glue_append_count(summary_place, summary, 1);
  sqlite_vfs_bind_main(&session_store, 0, 0);
  return glue_success((int64_t)result.row_count);
}

Modus_Answer sqlite_session_dirty_ranges(Glue_Place *ranges_place, Modus_Error_Record *error) {
  const int64_t operation = SQLITE_EXPORT_SESSION_DIRTY_RANGES;
  if (!session_database)
    return refuse_closed(error, operation);
  Glue_Place ranges = glue_place_read(ranges_place);
  if (!glue_place_valid(ranges))
    return refuse_place(error, operation, 1, ranges);
  uint64_t room = glue_append_room(ranges);
  Sqlite_Dirty_Range_Row *rows =
      ranges.address ? (Sqlite_Dirty_Range_Row *)(uintptr_t)ranges.address + ranges.count : 0;
  sqlite3_int64 total = sqlite_vfs_dirty_ranges(&session_store, rows, (sqlite3_int64)room);
  if ((uint64_t)total > room)
    return refuse_too_small(error, operation, 1, MODUS_ERROR_UNIT_RECORDS, room, (uint64_t)total);
  glue_append_count(ranges_place, ranges, (uint64_t)total);
  return glue_success((int64_t)total);
}

Modus_Answer sqlite_session_mark_synced(Modus_Error_Record *error) {
  if (!session_database)
    return refuse_closed(error, SQLITE_EXPORT_SESSION_MARK_SYNCED);
  sqlite_vfs_clear_dirty(&session_store);
  return glue_success(0);
}

Modus_Answer sqlite_session_info(Glue_Place *info_place, Modus_Error_Record *error) {
  const int64_t operation = SQLITE_EXPORT_SESSION_INFO;
  Glue_Place info = glue_place_read(info_place);
  if (!glue_place_valid(info))
    return refuse_place(error, operation, 1, info);
  if (glue_append_room(info) < 1)
    return refuse_too_small(error, operation, 1, MODUS_ERROR_UNIT_RECORDS, 0, 1);
  session_info_append(info_place, info);
  return glue_success(session_database ? 1 : 0);
}

Modus_Answer sqlite_session_last_diagnostic(Glue_Place *diagnostic_place, Modus_Error_Record *error) {
  const int64_t operation = SQLITE_EXPORT_SESSION_LAST_DIAGNOSTIC;
  Glue_Place diagnostic = glue_place_read(diagnostic_place);
  if (!glue_place_valid(diagnostic))
    return refuse_place(error, operation, 1, diagnostic);
  uint64_t room = glue_append_room(diagnostic);
  if (room < session_diagnostic_length)
    return refuse_too_small(error, operation, 1, MODUS_ERROR_UNIT_BYTES, room, session_diagnostic_length);
  diagnostic_write(diagnostic_place, diagnostic);
  return glue_success((int64_t)session_diagnostic_length);
}

Modus_Answer sqlite_session_close(Glue_Place *database_place, Modus_Error_Record *error) {
  const int64_t operation = SQLITE_EXPORT_SESSION_CLOSE;
  if (!session_database)
    return refuse_closed(error, operation);
  // The close rolls back an open transaction, which writes the database.
  Glue_Place database = glue_place_read(database_place);
  Modus_Answer checked = database_check(error, operation, 1, database);
  if (checked.outcome != MODUS_CALL_OUTCOME_SUCCEEDED)
    return checked;
  sqlite_vfs_bind_main(&session_store, (unsigned char *)(uintptr_t)database.address, (sqlite3_int64)database.count);
  int code = sqlite3_close(session_database);
  if (code != SQLITE_OK) {
    int extended = sqlite3_extended_errcode(session_database);
    diagnostic_set(sqlite3_errmsg(session_database));
    sqlite_vfs_bind_main(&session_store, 0, 0);
    return refuse_code(error, MODUS_CALL_OUTCOME_SUCCEEDED, operation, extended, 0, 0, 0, 1);
  }
  session_database = 0;
  session_end();
  return glue_success(0);
}

int64_t sqlite_version_number(void) { return (int64_t)sqlite3_libversion_number(); }
