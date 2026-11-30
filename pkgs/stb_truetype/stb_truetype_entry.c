// The exports of the module of stb_truetype 1.26 (src/md/c_packages.md): the
// vertical metrics of a TrueType font, and one glyph as an 8-bit alpha bitmap.
// Each call reads the font bytes that the caller lends, checks them, and then
// lets stb_truetype read them. The rasterizer takes its memory from a heap
// over the arena of the caller, and frees it before the call returns.
//
// stb_truetype trusts its input: it reads each offset of the font with no
// check of the end of the bytes. So stb_truetype_font_check and
// stb_truetype_glyph_check read each part of the font that the library reads
// in these exports, and refuse a font that points outside its bytes:
//
// - the offset table and the whole table directory;
// - the offset and the length of each table of the directory, among them
//   cmap, loca, head, glyf, hhea, hmtx, maxp, kern and GPOS;
// - the fields of head, hhea and maxp that the library reads, the length of
//   hmtx for each glyph, the length of loca for each glyph;
// - each cmap encoding record, and the cmap subtable that the library
//   chooses (formats 0, 4, 6, 12 and 13), with each idRangeOffset of format 4;
// - the glyph of the call, and each component of a composite glyph: its
//   loca range inside glyf, its contours, flags and coordinates, and the
//   depth and the count of its components.
//
// What stays trusted: the content of kern and GPOS (these exports make no
// kerning call, so the library reads only their offsets), the hinting
// instructions (the library skips them), and the transforms of composite
// glyphs (a hostile transform gives coordinates that wrap in 16 bits; the
// bitmap box comes from these coordinates, so each write stays inside the
// bitmap).
#include "lexpkgs_glue.h"
#include "stb_truetype_conf.h"
#define STB_TRUETYPE_IMPLEMENTATION
#include "stb_truetype.h"

// The number of each export in stb_truetype.manifest, from 1: the operation
// of its error record.
enum Stb_Truetype_Export {
  STB_TRUETYPE_EXPORT_READ_METRICS = 1,
  STB_TRUETYPE_EXPORT_RASTERIZE = 2,
};

// Plan value: the largest pixel height of a glyph.
#define STB_TRUETYPE_PIXEL_HEIGHT_LIMIT 1024
// Plan value: the largest width and height of a bitmap. The rasterizer
// indexes a pixel with an int, and 4096 * 4096 fits in an int.
#define STB_TRUETYPE_BITMAP_SIDE_LIMIT 4096
// Format property: the last codepoint of Unicode.
#define STB_TRUETYPE_CODEPOINT_LIMIT 0x10FFFF
// Format property: stb_truetype holds each offset of the font in an int.
#define STB_TRUETYPE_FONT_BYTES_LIMIT 0x7FFFFFFF
// Plan value: the depth of the components of a composite glyph. The library
// calls itself once for each level.
#define STB_TRUETYPE_COMPONENT_DEPTH_LIMIT 8
// Plan value: the glyphs that one composite glyph reads, with each component
// of each level: a bound on the work of one call.
#define STB_TRUETYPE_GLYPH_VISIT_LIMIT 256
// Format property: the sizes of the parts of a font that the library reads.
#define STB_TRUETYPE_OFFSET_TABLE_BYTES 12
#define STB_TRUETYPE_DIRECTORY_ENTRY_BYTES 16
#define STB_TRUETYPE_HEAD_BYTES 54
#define STB_TRUETYPE_HHEA_BYTES 36
#define STB_TRUETYPE_MAXP_BYTES 6
#define STB_TRUETYPE_GLYPH_HEADER_BYTES 10
// Format property: the flatness of the curves in pixels that
// stbtt_MakeGlyphBitmap uses.
#define STB_TRUETYPE_FLATNESS_PIXELS 0.35f

// Why a font is refused: the field "found" of the error record.
typedef enum Stb_Truetype_Fault {
  STB_TRUETYPE_FAULT_NONE = 0,
  STB_TRUETYPE_FAULT_FONT_TOO_SHORT = 1,
  STB_TRUETYPE_FAULT_TAG_UNKNOWN = 2,
  STB_TRUETYPE_FAULT_DIRECTORY_OUTSIDE = 3,
  STB_TRUETYPE_FAULT_TABLE_OUTSIDE = 4,
  STB_TRUETYPE_FAULT_TABLE_MISSING = 5,
  STB_TRUETYPE_FAULT_HEAD_DAMAGED = 6,
  STB_TRUETYPE_FAULT_HHEA_DAMAGED = 7,
  STB_TRUETYPE_FAULT_MAXP_DAMAGED = 8,
  STB_TRUETYPE_FAULT_HMTX_TOO_SHORT = 9,
  STB_TRUETYPE_FAULT_LOCA_TOO_SHORT = 10,
  STB_TRUETYPE_FAULT_CMAP_DAMAGED = 11,
  STB_TRUETYPE_FAULT_LIBRARY_REFUSED = 12,
  STB_TRUETYPE_FAULT_GLYPH_INDEX_OUTSIDE = 13,
  STB_TRUETYPE_FAULT_GLYPH_DAMAGED = 14,
  STB_TRUETYPE_FAULT_COMPONENTS_TOO_DEEP = 15,
  // The faults below give Operation_Unsupported: the font can be valid, and
  // stb_truetype does not read it.
  STB_TRUETYPE_FAULT_CFF_OUTLINES = 16,
  STB_TRUETYPE_FAULT_COLLECTION = 17,
  STB_TRUETYPE_FAULT_CMAP_FORMAT = 18,
  STB_TRUETYPE_FAULT_POINT_MATCHING = 19,
} Stb_Truetype_Fault;

// One row of stb_truetype_read_metrics (record Metrics of the manifest).
typedef struct Stb_Truetype_Metrics {
  int64_t ascent;       // Font units, from hhea.
  int64_t descent;      // Font units, from hhea; below the baseline it is negative.
  int64_t line_gap;     // Font units, from hhea.
  int64_t units_per_em; // From head.
  int64_t glyph_count;  // From maxp.
} Stb_Truetype_Metrics;
_Static_assert(sizeof(Stb_Truetype_Metrics) == 40U, "Stb_Truetype_Metrics size");

// One row of stb_truetype_rasterize (record Glyph of the manifest).
typedef struct Stb_Truetype_Glyph {
  int64_t width;  // Pixels.
  int64_t height; // Pixels.
  int64_t x_offset; // Pixels from the origin to the left column; right is positive.
  int64_t y_offset; // Pixels from the baseline to the top row; down is positive.
  int64_t advance_width;     // Font units, from hmtx.
  int64_t left_side_bearing; // Font units, from hmtx.
  int64_t glyph_index;
} Stb_Truetype_Glyph;
_Static_assert(sizeof(Stb_Truetype_Glyph) == 56U, "Stb_Truetype_Glyph size");

typedef struct Stb_Truetype_Table {
  uint64_t offset;
  uint64_t length;
} Stb_Truetype_Table;

// A font that stb_truetype_font_check accepted.
typedef struct Stb_Truetype_Font {
  const uint8_t *bytes;
  uint64_t count;
  Stb_Truetype_Table cmap;
  Stb_Truetype_Table loca;
  Stb_Truetype_Table glyf;
  uint32_t glyph_count;
  int long_offsets; // indexToLocFormat of head: 1 when loca holds 32-bit offsets.
  stbtt_fontinfo info;
} Stb_Truetype_Font;

// The result of a check: a fault, and the value that the error record names
// for an unsupported font (the tag or the format).
typedef struct Stb_Truetype_Check {
  Stb_Truetype_Fault fault;
  int64_t value;
} Stb_Truetype_Check;

static uint16_t stb_truetype_u16(const uint8_t *at) { return (uint16_t)((uint16_t)at[0] << 8 | at[1]); }

static int16_t stb_truetype_i16(const uint8_t *at) { return (int16_t)stb_truetype_u16(at); }

static uint32_t stb_truetype_u32(const uint8_t *at) {
  return (uint32_t)at[0] << 24 | (uint32_t)at[1] << 16 | (uint32_t)at[2] << 8 | (uint32_t)at[3];
}

static Stb_Truetype_Check stb_truetype_fault(Stb_Truetype_Fault fault) { return (Stb_Truetype_Check){fault, 0}; }

static int stb_truetype_fault_unsupported(Stb_Truetype_Fault fault) {
  return fault == STB_TRUETYPE_FAULT_CFF_OUTLINES || fault == STB_TRUETYPE_FAULT_COLLECTION ||
         fault == STB_TRUETYPE_FAULT_CMAP_FORMAT || fault == STB_TRUETYPE_FAULT_POINT_MATCHING;
}

static Modus_Answer stb_truetype_refuse_check(Modus_Error_Record *error, int64_t operation, Stb_Truetype_Check check) {
  if (stb_truetype_fault_unsupported(check.fault))
    return glue_refuse(error, MODUS_CALL_OUTCOME_OPERATION_UNSUPPORTED, operation, MODUS_ERROR_KIND_UNSUPPORTED,
                       MODUS_ERROR_UNIT_NONE, 1, check.value, 0, (int64_t)check.fault);
  return glue_refuse(error, MODUS_CALL_OUTCOME_DATA_DAMAGED, operation, MODUS_ERROR_KIND_DAMAGED, MODUS_ERROR_UNIT_BYTES,
                     1, 0, 0, (int64_t)check.fault);
}

static Modus_Answer stb_truetype_refuse_place(Modus_Error_Record *error, int64_t operation, int64_t argument,
                                              Glue_Place place) {
  return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_BAD_ADDRESS,
                     MODUS_ERROR_UNIT_BYTES, argument, (int64_t)place.capacity, 0, 0);
}

// The checks of the font bytes that every export needs: an empty font, and a
// font larger than the offsets of stb_truetype.
static int stb_truetype_font_place_refused(Modus_Error_Record *error, int64_t operation, Glue_Place font,
                                           Modus_Answer *answer) {
  if (!glue_place_valid(font)) {
    *answer = stb_truetype_refuse_place(error, operation, 1, font);
    return 1;
  }
  if (font.count == 0) {
    *answer = glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_EMPTY,
                          MODUS_ERROR_UNIT_BYTES, 1, 0, 0, 0);
    return 1;
  }
  if (font.count > STB_TRUETYPE_FONT_BYTES_LIMIT) {
    *answer = glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_TOO_LONG,
                          MODUS_ERROR_UNIT_BYTES, 1, (int64_t)font.count, STB_TRUETYPE_FONT_BYTES_LIMIT, 0);
    return 1;
  }
  return 0;
}

// The first entry of the directory with this tag, as stbtt__find_table
// finds it. The directory is inside the bytes when this runs.
static int stb_truetype_table_find(const uint8_t *bytes, uint32_t table_count, const char *tag,
                                   Stb_Truetype_Table *table) {
  for (uint32_t index = 0; index < table_count; index++) {
    const uint8_t *entry = bytes + STB_TRUETYPE_OFFSET_TABLE_BYTES + (uint64_t)index * STB_TRUETYPE_DIRECTORY_ENTRY_BYTES;
    if (entry[0] == (uint8_t)tag[0] && entry[1] == (uint8_t)tag[1] && entry[2] == (uint8_t)tag[2] &&
        entry[3] == (uint8_t)tag[3]) {
      table->offset = stb_truetype_u32(entry + 8);
      table->length = stb_truetype_u32(entry + 12);
      // stb_truetype reads an offset of 0 as a table that the font lacks.
      return table->offset != 0;
    }
  }
  return 0;
}

// The cmap subtable that stb_truetype chose: each read of
// stbtt_FindGlyphIndex for any codepoint must be inside the cmap table.
static Stb_Truetype_Check stb_truetype_cmap_subtable_check(const Stb_Truetype_Font *font) {
  uint64_t start = font->info.index_map;
  if (start < font->cmap.offset || start >= font->cmap.offset + font->cmap.length)
    return stb_truetype_fault(STB_TRUETYPE_FAULT_CMAP_DAMAGED);
  const uint8_t *subtable = font->bytes + start;
  uint64_t available = font->cmap.offset + font->cmap.length - start;
  if (available < 4)
    return stb_truetype_fault(STB_TRUETYPE_FAULT_CMAP_DAMAGED);
  uint16_t format = stb_truetype_u16(subtable);
  switch (format) {
  case 0: {
    // The library reads the bytes up to the length of the subtable.
    if (stb_truetype_u16(subtable + 2) > available)
      return stb_truetype_fault(STB_TRUETYPE_FAULT_CMAP_DAMAGED);
    return stb_truetype_fault(STB_TRUETYPE_FAULT_NONE);
  }
  case 6: {
    if (available < 10 || 10 + 2 * (uint64_t)stb_truetype_u16(subtable + 8) > available)
      return stb_truetype_fault(STB_TRUETYPE_FAULT_CMAP_DAMAGED);
    return stb_truetype_fault(STB_TRUETYPE_FAULT_NONE);
  }
  case 4: {
    if (available < 14)
      return stb_truetype_fault(STB_TRUETYPE_FAULT_CMAP_DAMAGED);
    uint64_t segment_count = stb_truetype_u16(subtable + 6) >> 1;
    uint64_t search_range = stb_truetype_u16(subtable + 8) >> 1;
    uint64_t entry_selector = stb_truetype_u16(subtable + 10);
    uint64_t range_shift = stb_truetype_u16(subtable + 12) >> 1;
    // The four arrays of segments, and the pad between the first two.
    if (segment_count == 0 || 16 + 8 * segment_count > available)
      return stb_truetype_fault(STB_TRUETYPE_FAULT_CMAP_DAMAGED);
    // The binary search of the library reads the endCount entry at the sum
    // of rangeShift and each halved searchRange at most: that entry must be
    // in the array. A font with the values of the specification passes.
    uint64_t last_entry = range_shift;
    for (uint64_t step = 1; step <= entry_selector && step < 16; step++)
      last_entry += search_range >> step;
    if (last_entry >= segment_count)
      return stb_truetype_fault(STB_TRUETYPE_FAULT_CMAP_DAMAGED);
    // A segment with an idRangeOffset reads the glyph array from its own
    // idRangeOffset entry, for each codepoint from start to end.
    uint64_t range_offsets = 14 + 6 * segment_count + 2;
    for (uint64_t segment = 0; segment < segment_count; segment++) {
      uint16_t end = stb_truetype_u16(subtable + 14 + 2 * segment);
      uint16_t first = stb_truetype_u16(subtable + 16 + 2 * segment_count + 2 * segment);
      uint16_t range_offset = stb_truetype_u16(subtable + range_offsets + 2 * segment);
      if (range_offset == 0 || first > end)
        continue;
      uint64_t last_read = range_offsets + 2 * segment + range_offset + 2 * (uint64_t)(end - first);
      if (last_read + 2 > available)
        return stb_truetype_fault(STB_TRUETYPE_FAULT_CMAP_DAMAGED);
    }
    return stb_truetype_fault(STB_TRUETYPE_FAULT_NONE);
  }
  case 12:
  case 13: {
    if (available < 16 || 16 + 12 * (uint64_t)stb_truetype_u32(subtable + 12) > available)
      return stb_truetype_fault(STB_TRUETYPE_FAULT_CMAP_DAMAGED);
    return stb_truetype_fault(STB_TRUETYPE_FAULT_NONE);
  }
  default:
    // Format 2 and the formats that stb_truetype does not know map no
    // codepoint: the library gives the glyph 0 for each one.
    return (Stb_Truetype_Check){STB_TRUETYPE_FAULT_CMAP_FORMAT, format};
  }
}

// Checks the font bytes, then lets stb_truetype read them: on success,
// font->info is ready for each read of these exports.
static Stb_Truetype_Check stb_truetype_font_check(Stb_Truetype_Font *font, Glue_Place place) {
  *font = (Stb_Truetype_Font){0};
  font->bytes = (const uint8_t *)(uintptr_t)place.address;
  font->count = place.count;
  const uint8_t *bytes = font->bytes;
  if (font->count < STB_TRUETYPE_OFFSET_TABLE_BYTES)
    return stb_truetype_fault(STB_TRUETYPE_FAULT_FONT_TOO_SHORT);
  uint32_t tag = stb_truetype_u32(bytes);
  if (tag == 0x4F54544FU) // OTTO: outlines in CFF.
    return (Stb_Truetype_Check){STB_TRUETYPE_FAULT_CFF_OUTLINES, tag};
  if (tag == 0x74746366U) // ttcf: a collection of fonts.
    return (Stb_Truetype_Check){STB_TRUETYPE_FAULT_COLLECTION, tag};
  if (tag != 0x00010000U && tag != 0x74727565U) // TrueType, or "true" of Apple.
    return stb_truetype_fault(STB_TRUETYPE_FAULT_TAG_UNKNOWN);

  uint32_t table_count = stb_truetype_u16(bytes + 4);
  if (STB_TRUETYPE_OFFSET_TABLE_BYTES + (uint64_t)table_count * STB_TRUETYPE_DIRECTORY_ENTRY_BYTES > font->count)
    return stb_truetype_fault(STB_TRUETYPE_FAULT_DIRECTORY_OUTSIDE);
  // Each table of the directory, not only the tables that these exports
  // use: stb_truetype keeps the offsets of kern and GPOS too.
  for (uint32_t index = 0; index < table_count; index++) {
    const uint8_t *entry = bytes + STB_TRUETYPE_OFFSET_TABLE_BYTES + (uint64_t)index * STB_TRUETYPE_DIRECTORY_ENTRY_BYTES;
    uint64_t offset = stb_truetype_u32(entry + 8);
    uint64_t length = stb_truetype_u32(entry + 12);
    if (offset + length > font->count)
      return stb_truetype_fault(STB_TRUETYPE_FAULT_TABLE_OUTSIDE);
  }

  Stb_Truetype_Table head, hhea, hmtx, maxp, outlines;
  if (!stb_truetype_table_find(bytes, table_count, "glyf", &font->glyf)) {
    if (stb_truetype_table_find(bytes, table_count, "CFF ", &outlines))
      return (Stb_Truetype_Check){STB_TRUETYPE_FAULT_CFF_OUTLINES, tag};
    return stb_truetype_fault(STB_TRUETYPE_FAULT_TABLE_MISSING);
  }
  if (!stb_truetype_table_find(bytes, table_count, "cmap", &font->cmap) ||
      !stb_truetype_table_find(bytes, table_count, "loca", &font->loca) ||
      !stb_truetype_table_find(bytes, table_count, "head", &head) ||
      !stb_truetype_table_find(bytes, table_count, "hhea", &hhea) ||
      !stb_truetype_table_find(bytes, table_count, "hmtx", &hmtx) ||
      !stb_truetype_table_find(bytes, table_count, "maxp", &maxp))
    return stb_truetype_fault(STB_TRUETYPE_FAULT_TABLE_MISSING);

  if (head.length < STB_TRUETYPE_HEAD_BYTES)
    return stb_truetype_fault(STB_TRUETYPE_FAULT_HEAD_DAMAGED);
  uint16_t location_format = stb_truetype_u16(bytes + head.offset + 50);
  if (location_format > 1 || stb_truetype_u16(bytes + head.offset + 18) == 0)
    return stb_truetype_fault(STB_TRUETYPE_FAULT_HEAD_DAMAGED);
  font->long_offsets = location_format == 1;

  if (maxp.length < STB_TRUETYPE_MAXP_BYTES)
    return stb_truetype_fault(STB_TRUETYPE_FAULT_MAXP_DAMAGED);
  font->glyph_count = stb_truetype_u16(bytes + maxp.offset + 4);
  if (font->glyph_count == 0)
    return stb_truetype_fault(STB_TRUETYPE_FAULT_MAXP_DAMAGED);

  // The scale of a pixel height divides by ascent - descent.
  if (hhea.length < STB_TRUETYPE_HHEA_BYTES)
    return stb_truetype_fault(STB_TRUETYPE_FAULT_HHEA_DAMAGED);
  int32_t ascent = stb_truetype_i16(bytes + hhea.offset + 4);
  int32_t descent = stb_truetype_i16(bytes + hhea.offset + 6);
  uint32_t long_metric_count = stb_truetype_u16(bytes + hhea.offset + 34);
  if (ascent - descent <= 0 || long_metric_count == 0 || long_metric_count > font->glyph_count)
    return stb_truetype_fault(STB_TRUETYPE_FAULT_HHEA_DAMAGED);

  // stbtt_GetGlyphHMetrics reads a long metric for each glyph below the
  // count of long metrics, and a left side bearing for each other glyph.
  if (4 * (uint64_t)long_metric_count + 2 * (uint64_t)(font->glyph_count - long_metric_count) > hmtx.length)
    return stb_truetype_fault(STB_TRUETYPE_FAULT_HMTX_TOO_SHORT);
  if (((uint64_t)font->glyph_count + 1) * (font->long_offsets ? 4U : 2U) > font->loca.length)
    return stb_truetype_fault(STB_TRUETYPE_FAULT_LOCA_TOO_SHORT);

  // stbtt_InitFont reads each encoding record, and keeps the subtable of
  // the last record that it knows.
  if (font->cmap.length < 4)
    return stb_truetype_fault(STB_TRUETYPE_FAULT_CMAP_DAMAGED);
  uint64_t record_count = stb_truetype_u16(bytes + font->cmap.offset + 2);
  if (4 + 8 * record_count > font->cmap.length)
    return stb_truetype_fault(STB_TRUETYPE_FAULT_CMAP_DAMAGED);
  for (uint64_t record = 0; record < record_count; record++) {
    if (stb_truetype_u32(bytes + font->cmap.offset + 4 + 8 * record + 4) >= font->cmap.length)
      return stb_truetype_fault(STB_TRUETYPE_FAULT_CMAP_DAMAGED);
  }

  if (!stbtt_InitFont(&font->info, (unsigned char *)(uintptr_t)bytes, 0))
    return stb_truetype_fault(STB_TRUETYPE_FAULT_LIBRARY_REFUSED);
  return stb_truetype_cmap_subtable_check(font);
}

// Checks one glyph as stbtt_GetGlyphShape reads it, with each component of
// a composite glyph. visits counts the glyphs of the whole tree.
static Stb_Truetype_Check stb_truetype_glyph_check(const Stb_Truetype_Font *font, uint32_t glyph, uint32_t depth,
                                                   uint32_t *visits) {
  if (depth > STB_TRUETYPE_COMPONENT_DEPTH_LIMIT || ++*visits > STB_TRUETYPE_GLYPH_VISIT_LIMIT)
    return stb_truetype_fault(STB_TRUETYPE_FAULT_COMPONENTS_TOO_DEEP);
  // The library gives no shape for a glyph past the count.
  if (glyph >= font->glyph_count)
    return stb_truetype_fault(STB_TRUETYPE_FAULT_NONE);
  const uint8_t *location = font->bytes + font->loca.offset;
  uint64_t first, last;
  if (font->long_offsets) {
    first = stb_truetype_u32(location + 4 * (uint64_t)glyph);
    last = stb_truetype_u32(location + 4 * (uint64_t)glyph + 4);
  } else {
    first = 2 * (uint64_t)stb_truetype_u16(location + 2 * (uint64_t)glyph);
    last = 2 * (uint64_t)stb_truetype_u16(location + 2 * (uint64_t)glyph + 2);
  }
  // An empty range is a glyph with no outline.
  if (first == last)
    return stb_truetype_fault(STB_TRUETYPE_FAULT_NONE);
  if (first > last || last > font->glyf.length || last - first < STB_TRUETYPE_GLYPH_HEADER_BYTES)
    return stb_truetype_fault(STB_TRUETYPE_FAULT_GLYPH_DAMAGED);
  const uint8_t *data = font->bytes + font->glyf.offset + first;
  uint64_t length = last - first;
  int16_t contour_count = stb_truetype_i16(data);

  if (contour_count > 0) {
    uint64_t cursor = STB_TRUETYPE_GLYPH_HEADER_BYTES + 2 * (uint64_t)contour_count;
    if (cursor + 2 > length)
      return stb_truetype_fault(STB_TRUETYPE_FAULT_GLYPH_DAMAGED);
    // The library counts its vertices from the end points: they must grow,
    // or it writes a vertex past its array.
    uint32_t previous_end = 0;
    for (int16_t contour = 0; contour < contour_count; contour++) {
      uint32_t end = stb_truetype_u16(data + STB_TRUETYPE_GLYPH_HEADER_BYTES + 2 * (uint64_t)contour);
      if (contour > 0 && end <= previous_end)
        return stb_truetype_fault(STB_TRUETYPE_FAULT_GLYPH_DAMAGED);
      previous_end = end;
    }
    uint32_t point_count = previous_end + 1;
    cursor += 2 + stb_truetype_u16(data + cursor);
    // The flags, as the library reads them, with the bytes of the
    // coordinates that each flag gives.
    uint64_t coordinate_bytes = 0;
    uint32_t repeat = 0;
    uint8_t flags = 0;
    int16_t contour = 0;
    uint32_t contour_start = 0;
    for (uint32_t point = 0; point < point_count; point++) {
      if (repeat == 0) {
        if (cursor >= length)
          return stb_truetype_fault(STB_TRUETYPE_FAULT_GLYPH_DAMAGED);
        flags = data[cursor++];
        if (flags & 8) {
          if (cursor >= length)
            return stb_truetype_fault(STB_TRUETYPE_FAULT_GLYPH_DAMAGED);
          repeat = data[cursor++];
        }
      } else {
        repeat--;
      }
      coordinate_bytes += (flags & 2) ? 1 : (flags & 16) ? 0 : 2;
      coordinate_bytes += (flags & 4) ? 1 : (flags & 32) ? 0 : 2;
      // A contour that starts off the curve takes its next point as its
      // start: a contour of one such point reads the point of the next
      // contour, or past the array of the library.
      if (point == contour_start && contour < contour_count) {
        uint32_t end = stb_truetype_u16(data + STB_TRUETYPE_GLYPH_HEADER_BYTES + 2 * (uint64_t)contour);
        if (!(flags & 1) && end == point)
          return stb_truetype_fault(STB_TRUETYPE_FAULT_GLYPH_DAMAGED);
        contour_start = end + 1;
        contour++;
      }
    }
    if (cursor + coordinate_bytes > length)
      return stb_truetype_fault(STB_TRUETYPE_FAULT_GLYPH_DAMAGED);
    return stb_truetype_fault(STB_TRUETYPE_FAULT_NONE);
  }

  if (contour_count < 0) {
    uint64_t cursor = STB_TRUETYPE_GLYPH_HEADER_BYTES;
    uint16_t component_flags;
    do {
      if (cursor + 4 > length)
        return stb_truetype_fault(STB_TRUETYPE_FAULT_GLYPH_DAMAGED);
      component_flags = stb_truetype_u16(data + cursor);
      uint32_t component = stb_truetype_u16(data + cursor + 2);
      cursor += 4;
      // Without ARGS_ARE_XY_VALUES the arguments name points to match,
      // which stb_truetype does not read.
      if (!(component_flags & 2))
        return (Stb_Truetype_Check){STB_TRUETYPE_FAULT_POINT_MATCHING, component_flags};
      cursor += (component_flags & 1) ? 4 : 2;
      if (component_flags & (1 << 3))
        cursor += 2;
      else if (component_flags & (1 << 6))
        cursor += 4;
      else if (component_flags & (1 << 7))
        cursor += 8;
      if (cursor > length)
        return stb_truetype_fault(STB_TRUETYPE_FAULT_GLYPH_DAMAGED);
      Stb_Truetype_Check check = stb_truetype_glyph_check(font, component, depth + 1, visits);
      if (check.fault != STB_TRUETYPE_FAULT_NONE)
        return check;
    } while (component_flags & (1 << 5));
  }
  return stb_truetype_fault(STB_TRUETYPE_FAULT_NONE);
}

Modus_Answer stb_truetype_read_metrics(const Glue_Place *font_place, Glue_Place *metrics_place,
                                       Modus_Error_Record *error) {
  const int64_t operation = STB_TRUETYPE_EXPORT_READ_METRICS;
  Glue_Place font_bytes = glue_place_read(font_place);
  Glue_Place metrics = glue_place_read(metrics_place);
  Modus_Answer answer;
  if (stb_truetype_font_place_refused(error, operation, font_bytes, &answer))
    return answer;
  if (!glue_place_valid(metrics))
    return stb_truetype_refuse_place(error, operation, 2, metrics);
  if (glue_append_room(metrics) < 1)
    return glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation, MODUS_ERROR_KIND_TOO_SMALL,
                       MODUS_ERROR_UNIT_RECORDS, 2, 0, 1, 0);
  Stb_Truetype_Font font;
  Stb_Truetype_Check check = stb_truetype_font_check(&font, font_bytes);
  if (check.fault != STB_TRUETYPE_FAULT_NONE)
    return stb_truetype_refuse_check(error, operation, check);
  int ascent, descent, line_gap;
  stbtt_GetFontVMetrics(&font.info, &ascent, &descent, &line_gap);
  Stb_Truetype_Metrics *row = (Stb_Truetype_Metrics *)(uintptr_t)metrics.address + metrics.count;
  *row = (Stb_Truetype_Metrics){ascent, descent, line_gap, stb_truetype_u16(font.bytes + font.info.head + 18),
                                font.glyph_count};
  glue_append_count(metrics_place, metrics, 1);
  return glue_success(1);
}

// A codepoint that the font lacks (its cmap gives the glyph 0) is refused
// with Nothing_Has_That_Name: the bitmap of the glyph 0, a box or nothing,
// would be a success that draws another character.
Modus_Answer stb_truetype_rasterize(const Glue_Place *font_place, int64_t codepoint, int64_t pixel_height,
                                    Glue_Place *bitmap_place, Glue_Place *glyph_place, Glue_Place *arena_place,
                                    Modus_Error_Record *error) {
  const int64_t operation = STB_TRUETYPE_EXPORT_RASTERIZE;
  Glue_Place font_bytes = glue_place_read(font_place);
  Glue_Place bitmap = glue_place_read(bitmap_place);
  Glue_Place glyph_rows = glue_place_read(glyph_place);
  Glue_Place arena = glue_place_read(arena_place);
  Modus_Answer answer;
  if (stb_truetype_font_place_refused(error, operation, font_bytes, &answer))
    return answer;
  if (codepoint < 0 || codepoint > STB_TRUETYPE_CODEPOINT_LIMIT)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_OUT_OF_RANGE,
                       MODUS_ERROR_UNIT_NONE, 2, codepoint, STB_TRUETYPE_CODEPOINT_LIMIT, 0);
  if (pixel_height < 1 || pixel_height > STB_TRUETYPE_PIXEL_HEIGHT_LIMIT)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_OUT_OF_RANGE,
                       MODUS_ERROR_UNIT_NONE, 3, pixel_height, STB_TRUETYPE_PIXEL_HEIGHT_LIMIT, 0);
  if (!glue_place_valid(bitmap))
    return stb_truetype_refuse_place(error, operation, 4, bitmap);
  if (!glue_place_valid(glyph_rows))
    return stb_truetype_refuse_place(error, operation, 5, glyph_rows);
  if (glue_append_room(glyph_rows) < 1)
    return glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation, MODUS_ERROR_KIND_TOO_SMALL,
                       MODUS_ERROR_UNIT_RECORDS, 5, 0, 1, 0);
  if (!glue_place_valid(arena))
    return stb_truetype_refuse_place(error, operation, 6, arena);

  Stb_Truetype_Font font;
  Stb_Truetype_Check check = stb_truetype_font_check(&font, font_bytes);
  if (check.fault != STB_TRUETYPE_FAULT_NONE)
    return stb_truetype_refuse_check(error, operation, check);
  // The library gives an int; a format 12 group can name any 32-bit glyph.
  uint32_t glyph = (uint32_t)stbtt_FindGlyphIndex(&font.info, (int)codepoint);
  if (glyph == 0)
    return glue_refuse(error, MODUS_CALL_OUTCOME_NOTHING_HAS_THAT_NAME, operation, MODUS_ERROR_KIND_ABSENT,
                       MODUS_ERROR_UNIT_NONE, 2, codepoint, 0, 0);
  if (glyph >= font.glyph_count)
    return stb_truetype_refuse_check(error, operation, stb_truetype_fault(STB_TRUETYPE_FAULT_GLYPH_INDEX_OUTSIDE));
  uint32_t visits = 0;
  check = stb_truetype_glyph_check(&font, glyph, 0, &visits);
  if (check.fault != STB_TRUETYPE_FAULT_NONE)
    return stb_truetype_refuse_check(error, operation, check);

  Modus_Heap heap;
  if (!glue_heap_open(&heap, arena))
    return glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation, MODUS_ERROR_KIND_FULL,
                       MODUS_ERROR_UNIT_BYTES, 6, (int64_t)arena.count, 0, 0);
  Stb_Truetype_Memory memory = {&heap, 0};
  font.info.userdata = &memory;
  float scale = stbtt_ScaleForPixelHeight(&font.info, (float)pixel_height);
  stbtt_vertex *vertices = 0;
  int vertex_count = stbtt_GetGlyphShape(&font.info, (int)glyph, &vertices);

  // The box of the bitmap holds each vertex and each control point, so each
  // edge of the rasterizer is inside the bitmap. For a sound font it is the
  // box of stbtt_GetGlyphBitmapBox: the box of the glyph header holds the
  // points too.
  int x0 = 0, y0 = 0, x1 = 0, y1 = 0;
  if (vertex_count > 0) {
    int low_x, low_y, high_x, high_y;
    if (!stbtt_GetGlyphBox(&font.info, (int)glyph, &low_x, &low_y, &high_x, &high_y))
      low_x = high_x = vertices[0].x, low_y = high_y = vertices[0].y;
    for (int index = 0; index < vertex_count; index++) {
      const stbtt_vertex *vertex = &vertices[index];
      int xs[3] = {vertex->x, vertex->cx, vertex->cx1};
      int ys[3] = {vertex->y, vertex->cy, vertex->cy1};
      int point_count = vertex->type == STBTT_vcubic ? 3 : vertex->type == STBTT_vcurve ? 2 : 1;
      for (int point = 0; point < point_count; point++) {
        low_x = xs[point] < low_x ? xs[point] : low_x;
        high_x = xs[point] > high_x ? xs[point] : high_x;
        low_y = ys[point] < low_y ? ys[point] : low_y;
        high_y = ys[point] > high_y ? ys[point] : high_y;
      }
    }
    x0 = STBTT_ifloor(low_x * scale);
    y0 = STBTT_ifloor(-high_y * scale);
    x1 = STBTT_iceil(high_x * scale);
    y1 = STBTT_iceil(-low_y * scale);
  }
  int64_t width = x1 - x0, height = y1 - y0;
  uint64_t needed = (uint64_t)width * (uint64_t)height;
  uint64_t room = glue_append_room(bitmap);
  if (memory.allocation_failed) {
    answer = glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation, MODUS_ERROR_KIND_FULL,
                         MODUS_ERROR_UNIT_BYTES, 6, (int64_t)arena.count, 0, 0);
  } else if (width > STB_TRUETYPE_BITMAP_SIDE_LIMIT || height > STB_TRUETYPE_BITMAP_SIDE_LIMIT) {
    answer = glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation,
                         MODUS_ERROR_KIND_OVER_LIMIT, MODUS_ERROR_UNIT_NONE, 4, width > height ? width : height,
                         STB_TRUETYPE_BITMAP_SIDE_LIMIT, 0);
  } else if (needed > room) {
    answer = glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation, MODUS_ERROR_KIND_TOO_SMALL,
                         MODUS_ERROR_UNIT_BYTES, 4, (int64_t)room, (int64_t)needed, 0);
  } else {
    if (needed > 0) {
      stbtt__bitmap target = {(int)width, (int)height, (int)width, glue_append_at(bitmap)};
      memset(target.pixels, 0, (size_t)needed);
      stbtt_Rasterize(&target, STB_TRUETYPE_FLATNESS_PIXELS, vertices, vertex_count, scale, scale, 0.0f, 0.0f, x0, y0,
                      1, &memory);
    }
    if (memory.allocation_failed) {
      answer = glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation, MODUS_ERROR_KIND_FULL,
                           MODUS_ERROR_UNIT_BYTES, 6, (int64_t)arena.count, 0, 0);
    } else {
      int advance_width, left_side_bearing;
      stbtt_GetGlyphHMetrics(&font.info, (int)glyph, &advance_width, &left_side_bearing);
      Stb_Truetype_Glyph *row = (Stb_Truetype_Glyph *)(uintptr_t)glyph_rows.address + glyph_rows.count;
      *row = (Stb_Truetype_Glyph){width, height, x0, y0, advance_width, left_side_bearing, glyph};
      glue_append_count(bitmap_place, bitmap, needed);
      glue_append_count(glyph_place, glyph_rows, 1);
      answer = glue_success((int64_t)needed);
    }
  }
  stbtt_FreeShape(&font.info, vertices);
  glue_heap_close(&heap);
  return answer;
}
