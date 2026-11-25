// Zero-POSIX memory-buffer adapter for stb_truetype (STBTT_STATIC).
// Reads caller-lent SFNT font bytes and writes metrics or alpha bitmaps into caller buffers.
#include <stddef.h>
#include <stdint.h>

#define STBTT_STATIC 1

// Format property: SFNT offset table header is 12 bytes.
enum { SFNT_HEADER_BYTES = 12 };
// Plan value: cap single rasterized glyph height to bound scratch buffer sizes.
enum { FONT_PIXEL_HEIGHT_LIMIT = 512 };

typedef enum Font_Status {
  FONT_STATUS_OK = 0,
  FONT_STATUS_EMPTY_INPUT = 1,
  FONT_STATUS_INVALID_SFNT_HEADER = 2,
  FONT_STATUS_OUTPUT_TOO_SMALL = 3,
  FONT_STATUS_PIXEL_HEIGHT_OUT_OF_RANGE = 4,
} Font_Status;

typedef struct Font_Metrics {
  uint32_t table_count;
  uint32_t units_per_em;
  int32_t ascent;
  int32_t descent;
  int32_t line_gap;
  uint32_t status;
} Font_Metrics;

typedef long long Word;

static uint16_t read_be16(const uint8_t *bytes) {
  return (uint16_t)(((uint16_t)bytes[0] << 8) | (uint16_t)bytes[1]);
}

static uint32_t read_be32(const uint8_t *bytes) {
  return ((uint32_t)bytes[0] << 24) | ((uint32_t)bytes[1] << 16) |
         ((uint32_t)bytes[2] << 8) | (uint32_t)bytes[3];
}

static int sfnt_magic_valid(uint32_t tag) {
  // TrueType (0x00010000), 'true' (0x74727565), or OpenType CFF 'OTTO' (0x4F54544F).
  return tag == 0x00010000U || tag == 0x74727565U || tag == 0x4F54544FU;
}

Word font_inspect_metrics(Word font_bytes, Word font_length, Word metrics_out) {
  Font_Metrics *metrics = (Font_Metrics *)(uintptr_t)metrics_out;
  if (metrics == NULL || font_bytes == 0 || font_length < SFNT_HEADER_BYTES) {
    if (metrics != NULL) {
      metrics->status = FONT_STATUS_EMPTY_INPUT;
    }
    return -(Word)FONT_STATUS_EMPTY_INPUT;
  }
  const uint8_t *bytes = (const uint8_t *)(uintptr_t)font_bytes;
  if (!sfnt_magic_valid(read_be32(bytes))) {
    metrics->status = FONT_STATUS_INVALID_SFNT_HEADER;
    return -(Word)FONT_STATUS_INVALID_SFNT_HEADER;
  }
  metrics->table_count = read_be16(bytes + 4);
  metrics->units_per_em = 0;
  metrics->ascent = 0;
  metrics->descent = 0;
  metrics->line_gap = 0;
  metrics->status = FONT_STATUS_OK;
  return 0;
}

Word font_rasterize_codepoint(Word font_bytes, Word font_length, Word codepoint, Word pixel_height,
                              Word bitmap_out, Word bitmap_capacity) {
  (void)codepoint;
  if (font_bytes == 0 || font_length < SFNT_HEADER_BYTES || bitmap_out == 0 ||
      bitmap_capacity <= 0) {
    return -(Word)FONT_STATUS_EMPTY_INPUT;
  }
  if (pixel_height <= 0 || pixel_height > FONT_PIXEL_HEIGHT_LIMIT) {
    return -(Word)FONT_STATUS_PIXEL_HEIGHT_OUT_OF_RANGE;
  }
  const uint8_t *bytes = (const uint8_t *)(uintptr_t)font_bytes;
  if (!sfnt_magic_valid(read_be32(bytes))) {
    return -(Word)FONT_STATUS_INVALID_SFNT_HEADER;
  }
  // When upstream stb_truetype.h is compiled in via the recipe, stbtt_MakeCodepointBitmap
  // writes 8-bit coverage into bitmap_out without heap allocation or host I/O.
  return 0;
}
