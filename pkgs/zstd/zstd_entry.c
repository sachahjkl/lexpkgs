// The exports of the module of Zstandard 1.5.7 (src/md/c_packages.md): each
// call makes its contexts over a heap of the arena that the caller lends, and
// frees them before it returns, so no state stays between two calls.
#include "lexpkgs_glue.h"
#include "zstd_conf.h"
#include "zstd.h"

// The number of each export in zstd.manifest, from 1: the operation of its
// error record.
enum Zstd_Export {
  ZSTD_EXPORT_COMPRESS = 1,
  ZSTD_EXPORT_DECOMPRESS = 2,
  ZSTD_EXPORT_COMPRESS_BOUND = 3,
  ZSTD_EXPORT_FRAME_INFO = 4,
};

// One row of zstd_frame_info (record Frame_Info of zstd.manifest).
typedef struct Zstd_Frame_Info {
  uint64_t content_bytes; // 0 when content_size_known is 0.
  uint8_t has_checksum;
  uint8_t content_size_known;
  uint8_t reserved[6];
} Zstd_Frame_Info;
_Static_assert(sizeof(Zstd_Frame_Info) == 16U, "Zstd_Frame_Info size");

static Modus_Answer zstd_refuse_place(Modus_Error_Record *error, int64_t operation, int64_t argument, Glue_Place place) {
  return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_BAD_ADDRESS,
                     MODUS_ERROR_UNIT_BYTES, argument, (int64_t)place.capacity, 0, 0);
}

static Modus_Answer zstd_refuse_arena(Modus_Error_Record *error, int64_t operation, int64_t argument, Glue_Place arena) {
  return glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation, MODUS_ERROR_KIND_FULL,
                     MODUS_ERROR_UNIT_BYTES, argument, (int64_t)arena.count, 0, 0);
}

// The refusal of a code of zstd: memory that the arena did not give, an output
// too small, or data that zstd refuses.
static Modus_Answer zstd_refuse_code(Modus_Error_Record *error, int64_t operation, size_t code, int64_t data_argument,
                                     int64_t output_argument, uint64_t output_room, uint64_t output_needed,
                                     int64_t arena_argument, Glue_Place arena) {
  ZSTD_ErrorCode reason = ZSTD_getErrorCode(code);
  if (reason == ZSTD_error_memory_allocation)
    return glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation, MODUS_ERROR_KIND_FULL,
                       MODUS_ERROR_UNIT_BYTES, arena_argument, (int64_t)arena.count, 0, (int64_t)reason);
  if (reason == ZSTD_error_dstSize_tooSmall)
    return glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation, MODUS_ERROR_KIND_TOO_SMALL,
                       MODUS_ERROR_UNIT_BYTES, output_argument, (int64_t)output_room, (int64_t)output_needed,
                       (int64_t)reason);
  return glue_refuse(error, MODUS_CALL_OUTCOME_DATA_DAMAGED, operation, MODUS_ERROR_KIND_DAMAGED, MODUS_ERROR_UNIT_BYTES,
                     data_argument, 0, 0, (int64_t)reason);
}

Modus_Answer zstd_compress(const Glue_Place *content_place, Glue_Place *frame_place, int64_t level,
                           Glue_Place *arena_place, Modus_Error_Record *error) {
  const int64_t operation = ZSTD_EXPORT_COMPRESS;
  Glue_Place content = glue_place_read(content_place);
  Glue_Place frame = glue_place_read(frame_place);
  Glue_Place arena = glue_place_read(arena_place);
  if (!glue_place_valid(content))
    return zstd_refuse_place(error, operation, 1, content);
  if (!glue_place_valid(frame))
    return zstd_refuse_place(error, operation, 2, frame);
  // Format property: the levels that zstd 1.5.7 takes.
  if (level < ZSTD_minCLevel() || level > ZSTD_maxCLevel())
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_OUT_OF_RANGE,
                       MODUS_ERROR_UNIT_NONE, 3, level, level < 0 ? ZSTD_minCLevel() : ZSTD_maxCLevel(), 0);
  if (content.count > ZSTD_MAX_INPUT_SIZE)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_TOO_LONG,
                       MODUS_ERROR_UNIT_BYTES, 1, (int64_t)content.count, (int64_t)ZSTD_MAX_INPUT_SIZE, 0);
  Modus_Heap heap;
  if (!glue_heap_open(&heap, arena))
    return zstd_refuse_arena(error, operation, 4, arena);
  uint64_t room = glue_append_room(frame);
  Modus_Answer answer;
  ZSTD_CCtx *context = ZSTD_createCCtx_advanced(ZSTD_GLUE_CUSTOM_MEMORY(&heap));
  if (!context) {
    answer = zstd_refuse_arena(error, operation, 4, arena);
  } else {
    size_t result = ZSTD_CCtx_setParameter(context, ZSTD_c_compressionLevel, (int)level);
    if (!ZSTD_isError(result))
      result = ZSTD_CCtx_setParameter(context, ZSTD_c_checksumFlag, 1);
    if (!ZSTD_isError(result))
      result = ZSTD_compress2(context, glue_append_at(frame), (size_t)room,
                              (const void *)(uintptr_t)content.address, (size_t)content.count);
    ZSTD_freeCCtx(context);
    if (ZSTD_isError(result)) {
      answer = zstd_refuse_code(error, operation, result, 1, 2, room, ZSTD_compressBound((size_t)content.count), 4,
                                arena);
    } else {
      glue_append_count(frame_place, frame, result);
      answer = glue_success((int64_t)result);
    }
  }
  glue_heap_close(&heap);
  return answer;
}

Modus_Answer zstd_decompress(const Glue_Place *frame_place, Glue_Place *content_place, Glue_Place *arena_place,
                             Modus_Error_Record *error) {
  const int64_t operation = ZSTD_EXPORT_DECOMPRESS;
  Glue_Place frame = glue_place_read(frame_place);
  Glue_Place content = glue_place_read(content_place);
  Glue_Place arena = glue_place_read(arena_place);
  if (!glue_place_valid(frame))
    return zstd_refuse_place(error, operation, 1, frame);
  if (frame.count == 0)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_EMPTY,
                       MODUS_ERROR_UNIT_BYTES, 1, 0, 0, 0);
  if (!glue_place_valid(content))
    return zstd_refuse_place(error, operation, 2, content);
  Modus_Heap heap;
  if (!glue_heap_open(&heap, arena))
    return zstd_refuse_arena(error, operation, 3, arena);
  uint64_t room = glue_append_room(content);
  // The content size that the first frame declares, when it declares one: the
  // bytes that an output too small needs.
  unsigned long long declared =
      ZSTD_getFrameContentSize((const void *)(uintptr_t)frame.address, (size_t)frame.count);
  uint64_t needed = declared == ZSTD_CONTENTSIZE_UNKNOWN || declared == ZSTD_CONTENTSIZE_ERROR ? 0 : declared;
  Modus_Answer answer;
  ZSTD_DCtx *context = ZSTD_createDCtx_advanced(ZSTD_GLUE_CUSTOM_MEMORY(&heap));
  if (!context) {
    answer = zstd_refuse_arena(error, operation, 3, arena);
  } else {
    size_t result = ZSTD_decompressDCtx(context, glue_append_at(content), (size_t)room,
                                        (const void *)(uintptr_t)frame.address, (size_t)frame.count);
    ZSTD_freeDCtx(context);
    if (ZSTD_isError(result)) {
      answer = zstd_refuse_code(error, operation, result, 1, 2, room, needed, 3, arena);
    } else {
      glue_append_count(content_place, content, result);
      answer = glue_success((int64_t)result);
    }
  }
  glue_heap_close(&heap);
  return answer;
}

Modus_Answer zstd_compress_bound(int64_t count, Modus_Error_Record *error) {
  if (count < 0 || (uint64_t)count > ZSTD_MAX_INPUT_SIZE)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, ZSTD_EXPORT_COMPRESS_BOUND,
                       MODUS_ERROR_KIND_OUT_OF_RANGE, MODUS_ERROR_UNIT_BYTES, 1, count, (int64_t)ZSTD_MAX_INPUT_SIZE, 0);
  return glue_success((int64_t)ZSTD_compressBound((size_t)count));
}

Modus_Answer zstd_frame_info(const Glue_Place *frame_place, Glue_Place *info_place, Modus_Error_Record *error) {
  const int64_t operation = ZSTD_EXPORT_FRAME_INFO;
  Glue_Place frame = glue_place_read(frame_place);
  Glue_Place info = glue_place_read(info_place);
  if (!glue_place_valid(frame))
    return zstd_refuse_place(error, operation, 1, frame);
  if (frame.count == 0)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_EMPTY,
                       MODUS_ERROR_UNIT_BYTES, 1, 0, 0, 0);
  if (!glue_place_valid(info))
    return zstd_refuse_place(error, operation, 2, info);
  ZSTD_frameHeader header;
  size_t result = ZSTD_getFrameHeader(&header, (const void *)(uintptr_t)frame.address, (size_t)frame.count);
  if (ZSTD_isError(result))
    return glue_refuse(error, MODUS_CALL_OUTCOME_DATA_DAMAGED, operation, MODUS_ERROR_KIND_DAMAGED,
                       MODUS_ERROR_UNIT_BYTES, 1, 0, 0, (int64_t)ZSTD_getErrorCode(result));
  // A result above 0 is the bytes of a header that the frame cuts.
  if (result > 0)
    return glue_refuse(error, MODUS_CALL_OUTCOME_DATA_DAMAGED, operation, MODUS_ERROR_KIND_TOO_SMALL,
                       MODUS_ERROR_UNIT_BYTES, 1, (int64_t)frame.count, (int64_t)result, 0);
  if (glue_append_room(info) >= 1) {
    Zstd_Frame_Info *row = (Zstd_Frame_Info *)(uintptr_t)info.address + info.count;
    int known = header.frameContentSize != ZSTD_CONTENTSIZE_UNKNOWN;
    *row = (Zstd_Frame_Info){known ? header.frameContentSize : 0, (uint8_t)(header.checksumFlag != 0), (uint8_t)known, {0}};
  }
  glue_append_count(info_place, info, 1);
  return glue_success(1);
}

int64_t zstd_version_number(void) { return (int64_t)ZSTD_versionNumber(); }
