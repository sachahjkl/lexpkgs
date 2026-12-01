// The shared glue of the C packages of lexpkgs (src/md/c_packages.md): the
// call form of an export that can fail, the error record, the table places
// of the parameters, and the heap of one call over the arena that the caller
// lends. Each <name>_entry.c includes this header only.
#ifndef LEXPKGS_GLUE_H
#define LEXPKGS_GLUE_H

#include "modus_call_outcome.h"
#include "modus_errors.h"
#include "modus_module.h"
#include "modus_thin_libc.h"

// A Text parameter: the address of its UTF-8 bytes and their count.
typedef struct Glue_Text {
  const uint8_t *address;
  uint64_t count;
} Glue_Text;
_Static_assert(sizeof(Glue_Text) == 16U, "Glue_Text size");

// A Table or Bytes parameter (module.Table_Place of modus).
typedef Modus_Module_Table_Place Glue_Place;

static inline Modus_Answer glue_success(int64_t value) {
  return (Modus_Answer){MODUS_CALL_OUTCOME_SUCCEEDED, value};
}

// The one way a glue export fails: it fills the record of the caller and
// gives the outcome with a value of 0. operation is the number of the export
// in its manifest, from 1, as modus numbers the exports of a module file.
static inline Modus_Answer glue_refuse(Modus_Error_Record *error, Modus_Call_Outcome outcome, int64_t operation,
                                       Modus_Error_Kind kind, Modus_Error_Unit unit, int64_t argument, int64_t value,
                                       int64_t limit, int64_t found) {
  if (error) {
    error->kind = kind;
    error->unit = unit;
    error->operation = operation;
    error->argument = argument;
    error->value = value;
    error->limit = limit;
    error->found = found;
  }
  return (Modus_Answer){outcome, 0};
}

// The copy of a place before its check: the caller can change its memory
// while the export runs, so the export reads the place once.
static inline Glue_Place glue_place_read(const Glue_Place *place) {
  Glue_Place copy = {0, 0, 0};
  if (place) {
    const volatile Glue_Place *shared = place;
    copy.address = shared->address;
    copy.count = shared->count;
    copy.capacity = shared->capacity;
  }
  return copy;
}

static inline Glue_Text glue_text_read(const Glue_Text *text) {
  Glue_Text copy = {0, 0};
  if (text) {
    const volatile Glue_Text *shared = text;
    copy.address = shared->address;
    copy.count = shared->count;
  }
  return copy;
}

// The free records after count of an Append place: none when the count is at
// or past the capacity (the Append rule of the module contract).
static inline uint64_t glue_append_room(Glue_Place place) {
  return place.count < place.capacity ? place.capacity - place.count : 0;
}

// The first free byte of an Append place of bytes.
static inline uint8_t *glue_append_at(Glue_Place place) {
  return (uint8_t *)(uintptr_t)place.address + place.count;
}

// Stores the count of an Append place: its count on entry, from the copy that
// the export checked, plus the records of the answer, with saturation.
static inline void glue_append_count(Glue_Place *place, Glue_Place checked, uint64_t added) {
  uint64_t count = checked.count + added;
  place->count = count < checked.count ? UINT64_MAX : count;
}

// A place whose address is 0 with a count or a capacity names no memory, and
// a place that holds more rows than its room is damaged: an entry checks it
// here, in its own process, and does not count on the host that isolates it.
static inline int glue_place_valid(Glue_Place place) {
  if (place.count > place.capacity)
    return 0;
  return place.address != 0 || (place.count == 0 && place.capacity == 0);
}

// The heap of one call over the arena place: malloc and its kin use it until
// glue_heap_close. Gives 0 when the arena cannot hold one block.
static inline int glue_heap_open(Modus_Heap *heap, Glue_Place arena) {
  if (arena.address == 0 || arena.count == 0)
    return 0;
  if (modus_heap_init(heap, (void *)(uintptr_t)arena.address, (size_t)arena.count) != 0)
    return 0;
  modus_heap_use(heap);
  return 1;
}

// Ends the heap of the call, and gives the bytes still in use: 0 when the
// library gave back each block.
static inline size_t glue_heap_close(Modus_Heap *heap) {
  modus_heap_use(0);
  return heap->live_bytes;
}

#endif
