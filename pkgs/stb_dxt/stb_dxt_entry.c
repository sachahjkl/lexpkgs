// BC4 and BC5 both use sixteen texels and eight encoded bytes per channel.
#include "lexpkgs_glue.h"
#include <string.h>
#define STB_DXT_IMPLEMENTATION
#define STB_DXT_STATIC
#define STBD_FABS(x) __builtin_fabs(x)
#include "stb_dxt.h"

Modus_Answer stb_dxt_encode(const Glue_Place *pixels_place, Glue_Place *encoded_place, Modus_Error_Record *error) {
  const int64_t operation = 1;
  Glue_Place pixels = glue_place_read(pixels_place);
  Glue_Place encoded = glue_place_read(encoded_place);
  if (!glue_place_valid(pixels) || !glue_place_valid(encoded))
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_BAD_ADDRESS,
                       MODUS_ERROR_UNIT_BYTES, !glue_place_valid(pixels) ? 1 : 2, 0, 0, 0);
  if (pixels.count != 16 && pixels.count != 32)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_BAD_VALUE,
                       MODUS_ERROR_UNIT_BYTES, 1, (int64_t)pixels.count, 32, 0);
  uint64_t size = pixels.count / 2;
  uint64_t room = glue_append_room(encoded);
  if (room < size)
    return glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation, MODUS_ERROR_KIND_TOO_SMALL,
                       MODUS_ERROR_UNIT_BYTES, 2, (int64_t)room, (int64_t)size, 0);

  // The caller can append over the input. Finish both channels before writing.
  uint8_t block[16];
  const uint8_t *source = (const uint8_t *)(uintptr_t)pixels.address;
  if (pixels.count == 16)
    stb_compress_bc4_block(block, source);
  else
    stb_compress_bc5_block(block, source);
  memcpy(glue_append_at(encoded), block, size);
  glue_append_count(encoded_place, encoded, size);
  return glue_success((int64_t)size);
}
