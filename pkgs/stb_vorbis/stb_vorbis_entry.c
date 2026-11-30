// The exports of the module of stb_vorbis 1.22 (src/md/c_packages.md). Each
// call opens a decoder over the arena that the caller lends and closes it
// before it returns, so no state stays between two calls.
#include "lexpkgs_glue.h"
#include "stb_vorbis_conf.h"
#define STB_VORBIS_HEADER_ONLY
#include "stb_vorbis.c"

// The number of each export in stb_vorbis.manifest, from 1: the operation of
// its error record.
enum Stb_Vorbis_Export {
  STB_VORBIS_EXPORT_READ_INFO = 1,
  STB_VORBIS_EXPORT_DECODE = 2,
};

// One row of stb_vorbis_read_info and stb_vorbis_decode (record Stream_Info
// of stb_vorbis.manifest).
typedef struct Stb_Vorbis_Stream_Info {
  uint32_t channels;
  uint32_t sample_rate;
  uint64_t frames; // 0 when frames_known is 0.
  uint8_t frames_known;
  uint8_t reserved[7];
} Stb_Vorbis_Stream_Info;
_Static_assert(sizeof(Stb_Vorbis_Stream_Info) == 24U, "Stb_Vorbis_Stream_Info size");

// Format property: the fixed header of an Ogg page, up to its count of
// segments (RFC 3533, section 6).
#define STB_VORBIS_OGG_PAGE_HEADER_BYTES 27U

// Format property: stb_vorbis_open_memory and stb_vorbis_alloc take their
// lengths as an int.
#define STB_VORBIS_LENGTH_LIMIT ((uint64_t)INT_MAX)

// Computed: stb_vorbis rounds each block of its arena to 8 bytes, and puts
// floats and pointers there, so the arena starts on 16 bytes.
#define STB_VORBIS_ARENA_ALIGNMENT 16U

// Inline capacity: the samples of one step of the decode, on the stack. It
// holds at least one frame of STB_VORBIS_MAX_CHANNELS channels.
#define STB_VORBIS_STEP_SAMPLES 4096
_Static_assert(STB_VORBIS_STEP_SAMPLES >= STB_VORBIS_MAX_CHANNELS, "one frame fits one step");

static Modus_Answer stb_vorbis_refuse_place(Modus_Error_Record *error, int64_t operation, int64_t argument,
                                            Glue_Place place) {
  return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_BAD_ADDRESS,
                     MODUS_ERROR_UNIT_BYTES, argument, (int64_t)place.capacity, 0, 0);
}

static Modus_Answer stb_vorbis_refuse_arena(Modus_Error_Record *error, int64_t operation, int64_t argument,
                                            Glue_Place arena, int64_t found) {
  return glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation, MODUS_ERROR_KIND_FULL,
                     MODUS_ERROR_UNIT_BYTES, argument, (int64_t)arena.count, 0, found);
}

// The refusal of a code of stb_vorbis: memory that the arena did not give, or
// data that stb_vorbis refuses.
static Modus_Answer stb_vorbis_refuse_code(Modus_Error_Record *error, int64_t operation, int code,
                                           int64_t stream_argument, int64_t arena_argument, Glue_Place arena) {
  if (code == VORBIS_outofmem)
    return stb_vorbis_refuse_arena(error, operation, arena_argument, arena, code);
  return glue_refuse(error, MODUS_CALL_OUTCOME_DATA_DAMAGED, operation, MODUS_ERROR_KIND_DAMAGED,
                     MODUS_ERROR_UNIT_BYTES, stream_argument, 0, 0, code);
}

// The checks that both exports make before they open a decoder.
static Modus_Answer stb_vorbis_check_stream(Modus_Error_Record *error, int64_t operation, Glue_Place stream) {
  if (!glue_place_valid(stream))
    return stb_vorbis_refuse_place(error, operation, 1, stream);
  if (stream.count == 0)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_EMPTY,
                       MODUS_ERROR_UNIT_BYTES, 1, 0, 0, 0);
  if (stream.count > STB_VORBIS_LENGTH_LIMIT)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_TOO_LONG,
                       MODUS_ERROR_UNIT_BYTES, 1, (int64_t)stream.count, (int64_t)STB_VORBIS_LENGTH_LIMIT, 0);
  return glue_success(0);
}

// The arena of a decoder: the bytes of the place from its first aligned byte,
// at most the length that stb_vorbis takes. Gives 0 when no byte is left.
static int stb_vorbis_arena_of(Glue_Place arena, stb_vorbis_alloc *memory) {
  if (arena.address == 0)
    return 0;
  uint64_t padding = (STB_VORBIS_ARENA_ALIGNMENT - (arena.address % STB_VORBIS_ARENA_ALIGNMENT)) %
                     STB_VORBIS_ARENA_ALIGNMENT;
  if (arena.count <= padding)
    return 0;
  uint64_t length = arena.count - padding;
  if (length > STB_VORBIS_LENGTH_LIMIT)
    length = STB_VORBIS_LENGTH_LIMIT;
  memory->alloc_buffer = (char *)(uintptr_t)(arena.address + padding);
  memory->alloc_buffer_length_in_bytes = (int)length;
  return 1;
}

// stb_vorbis reads a stream up to its last whole page and takes a cut page
// as the end, so a cut stream would give fewer frames as a success. The pages
// of a whole stream end at its last byte.
static int stb_vorbis_pages_whole(const uint8_t *bytes, uint64_t count) {
  uint64_t offset = 0;
  while (offset < count) {
    uint64_t left = count - offset;
    const uint8_t *page = bytes + offset;
    if (left < STB_VORBIS_OGG_PAGE_HEADER_BYTES || page[0] != 'O' || page[1] != 'g' || page[2] != 'g' ||
        page[3] != 'S')
      return 0;
    uint64_t segments = page[STB_VORBIS_OGG_PAGE_HEADER_BYTES - 1];
    if (left < STB_VORBIS_OGG_PAGE_HEADER_BYTES + segments)
      return 0;
    uint64_t size = STB_VORBIS_OGG_PAGE_HEADER_BYTES + segments;
    for (uint64_t segment = 0; segment < segments; segment++)
      size += page[STB_VORBIS_OGG_PAGE_HEADER_BYTES + segment];
    if (left < size)
      return 0;
    offset += size;
  }
  return 1;
}

// Opens a decoder over the arena, and checks that the stream is whole.
// Gives 0 and the refusal when it cannot.
static stb_vorbis *stb_vorbis_glue_open(Modus_Error_Record *error, int64_t operation, Glue_Place stream,
                                        int64_t arena_argument, Glue_Place arena, Modus_Answer *refusal) {
  stb_vorbis_alloc memory;
  if (!stb_vorbis_arena_of(arena, &memory)) {
    *refusal = stb_vorbis_refuse_arena(error, operation, arena_argument, arena, 0);
    return 0;
  }
  int code = VORBIS__no_error;
  stb_vorbis *decoder =
      stb_vorbis_open_memory((const unsigned char *)(uintptr_t)stream.address, (int)stream.count, &code, &memory);
  if (!decoder) {
    *refusal = stb_vorbis_refuse_code(error, operation, code, 1, arena_argument, arena);
    return 0;
  }
  if (!stb_vorbis_pages_whole((const uint8_t *)(uintptr_t)stream.address, stream.count)) {
    stb_vorbis_close(decoder);
    *refusal = stb_vorbis_refuse_code(error, operation, VORBIS_unexpected_eof, 1, arena_argument, arena);
    return 0;
  }
  return decoder;
}

// Appends one row when the table has room; the count grows by one in each
// case, as the Append rule of the module contract asks.
static void stb_vorbis_append_info(Glue_Place *info_place, Glue_Place info, Stb_Vorbis_Stream_Info row) {
  if (glue_append_room(info) >= 1)
    ((Stb_Vorbis_Stream_Info *)(uintptr_t)info.address)[info.count] = row;
  glue_append_count(info_place, info, 1);
}

Modus_Answer stb_vorbis_read_info(const Glue_Place *stream_place, Glue_Place *info_place, Glue_Place *arena_place,
                                  Modus_Error_Record *error) {
  const int64_t operation = STB_VORBIS_EXPORT_READ_INFO;
  Glue_Place stream = glue_place_read(stream_place);
  Glue_Place info = glue_place_read(info_place);
  Glue_Place arena = glue_place_read(arena_place);
  Modus_Answer answer = stb_vorbis_check_stream(error, operation, stream);
  if (answer.outcome != MODUS_CALL_OUTCOME_SUCCEEDED)
    return answer;
  if (!glue_place_valid(info))
    return stb_vorbis_refuse_place(error, operation, 2, info);
  stb_vorbis *decoder = stb_vorbis_glue_open(error, operation, stream, 3, arena, &answer);
  if (!decoder)
    return answer;
  stb_vorbis_info facts = stb_vorbis_get_info(decoder);
  // stb_vorbis gives 0 when the last page carries no position.
  unsigned int frames = stb_vorbis_stream_length_in_samples(decoder);
  stb_vorbis_close(decoder);
  Stb_Vorbis_Stream_Info row = {(uint32_t)facts.channels, facts.sample_rate, frames, (uint8_t)(frames != 0), {0}};
  stb_vorbis_append_info(info_place, info, row);
  return glue_success(1);
}

Modus_Answer stb_vorbis_decode(const Glue_Place *stream_place, Glue_Place *samples_place, Glue_Place *info_place,
                               Glue_Place *arena_place, Modus_Error_Record *error) {
  const int64_t operation = STB_VORBIS_EXPORT_DECODE;
  Glue_Place stream = glue_place_read(stream_place);
  Glue_Place samples = glue_place_read(samples_place);
  Glue_Place info = glue_place_read(info_place);
  Glue_Place arena = glue_place_read(arena_place);
  Modus_Answer answer = stb_vorbis_check_stream(error, operation, stream);
  if (answer.outcome != MODUS_CALL_OUTCOME_SUCCEEDED)
    return answer;
  if (!glue_place_valid(samples))
    return stb_vorbis_refuse_place(error, operation, 2, samples);
  if (!glue_place_valid(info))
    return stb_vorbis_refuse_place(error, operation, 3, info);
  stb_vorbis *decoder = stb_vorbis_glue_open(error, operation, stream, 4, arena, &answer);
  if (!decoder)
    return answer;
  stb_vorbis_info facts = stb_vorbis_get_info(decoder);
  int channels = facts.channels;
  // A step holds whole frames, so each step ends on a frame.
  int step_samples = STB_VORBIS_STEP_SAMPLES / channels * channels;
  short step[STB_VORBIS_STEP_SAMPLES];
  uint64_t room = glue_append_room(samples);
  uint8_t *output = glue_append_at(samples);
  uint64_t frames = 0;
  uint64_t written = 0;
  int fits = 1;
  for (;;) {
    int step_frames = stb_vorbis_get_samples_short_interleaved(decoder, channels, step, step_samples);
    if (step_frames <= 0)
      break;
    uint64_t step_bytes = (uint64_t)step_frames * (uint64_t)channels * sizeof(short);
    // An output too small gets no byte: the decode goes on to count the bytes
    // that the caller must lend.
    if (fits && step_bytes <= room - written) {
      memcpy(output + written, step, step_bytes);
      written += step_bytes;
    } else {
      fits = 0;
    }
    frames += (uint64_t)step_frames;
  }
  int code = stb_vorbis_get_error(decoder);
  stb_vorbis_close(decoder);
  if (code != VORBIS__no_error)
    return stb_vorbis_refuse_code(error, operation, code, 1, 4, arena);
  uint64_t needed = frames * (uint64_t)channels * sizeof(short);
  if (!fits)
    return glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation,
                       MODUS_ERROR_KIND_TOO_SMALL, MODUS_ERROR_UNIT_BYTES, 2, (int64_t)room, (int64_t)needed, 0);
  glue_append_count(samples_place, samples, written);
  Stb_Vorbis_Stream_Info row = {(uint32_t)channels, facts.sample_rate, frames, 1, {0}};
  stb_vorbis_append_info(info_place, info, row);
  return glue_success((int64_t)written);
}
