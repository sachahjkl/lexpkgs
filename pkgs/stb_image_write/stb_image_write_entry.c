// The export of the module of stb_image_write 1.16 (src/md/c_packages.md):
// each call encodes the pixels that the caller lends through the write
// callbacks of the library. The PNG compression uses a heap of the arena that
// the caller lends, which is empty again at return.
#include "lexpkgs_glue.h"
#include "stb_image_write_conf.h"
#define STB_IMAGE_WRITE_IMPLEMENTATION
#include "stb_image_write.h"

// The number of each export in stb_image_write.manifest, from 1: the
// operation of its error record.
enum Stb_Image_Write_Export {
  STB_IMAGE_WRITE_EXPORT_ENCODE = 1,
};

// enum Image_Format of stb_image_write.manifest.
typedef enum Stb_Image_Write_Format {
  STB_IMAGE_WRITE_FORMAT_PNG = 1,
  STB_IMAGE_WRITE_FORMAT_BMP = 2,
  STB_IMAGE_WRITE_FORMAT_TGA = 3,
} Stb_Image_Write_Format;

// Format property: the bytes of one RGBA8 pixel, as stb_image_write reads
// them with 4 components.
#define STB_IMAGE_WRITE_RGBA_BYTES 4

// The output of one pass of the callbacks. With no output, the pass counts
// the bytes of the file only: the export writes nothing until it knows that
// the whole file fits.
typedef struct Stb_Image_Write_Sink {
  uint8_t *output;
  uint64_t room;
  uint64_t count;
} Stb_Image_Write_Sink;

static void stb_image_write_sink_write(void *context, void *data, int size) {
  Stb_Image_Write_Sink *sink = (Stb_Image_Write_Sink *)context;
  if (size <= 0)
    return;
  if (sink->output && (uint64_t)size <= sink->room - sink->count)
    memcpy(sink->output + sink->count, data, (size_t)size);
  sink->count += (uint64_t)size;
}

// One pass of stb_image_write. Gives 0 when stb_image_write fails: after the
// checks of the export, only an allocation of the PNG compression can fail.
static int stb_image_write_pass(Stb_Image_Write_Format format, int width, int height, const void *pixels,
                                Stb_Image_Write_Sink *sink) {
  // The static settings of stb_image_write keep the values of the last call.
  stbi_write_png_compression_level = 8;
  stbi_write_force_png_filter = -1;
  stbi_write_tga_with_rle = 1;
  stbi_flip_vertically_on_write(0);
  switch (format) {
  case STB_IMAGE_WRITE_FORMAT_PNG:
    return stbi_write_png_to_func(stb_image_write_sink_write, sink, width, height, STB_IMAGE_WRITE_RGBA_BYTES, pixels,
                                  width * STB_IMAGE_WRITE_RGBA_BYTES);
  case STB_IMAGE_WRITE_FORMAT_BMP:
    return stbi_write_bmp_to_func(stb_image_write_sink_write, sink, width, height, STB_IMAGE_WRITE_RGBA_BYTES, pixels);
  case STB_IMAGE_WRITE_FORMAT_TGA:
    return stbi_write_tga_to_func(stb_image_write_sink_write, sink, width, height, STB_IMAGE_WRITE_RGBA_BYTES, pixels);
  }
  return 0;
}

static Modus_Answer stb_image_write_refuse_place(Modus_Error_Record *error, int64_t argument, Glue_Place place) {
  return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, STB_IMAGE_WRITE_EXPORT_ENCODE,
                     MODUS_ERROR_KIND_BAD_ADDRESS, MODUS_ERROR_UNIT_BYTES, argument, (int64_t)place.capacity, 0, 0);
}

static Modus_Answer stb_image_write_refuse_arena(Modus_Error_Record *error, Glue_Place arena) {
  return glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, STB_IMAGE_WRITE_EXPORT_ENCODE,
                     MODUS_ERROR_KIND_FULL, MODUS_ERROR_UNIT_BYTES, 6, (int64_t)arena.count, 0, 0);
}

Modus_Answer stb_image_write_encode(const Glue_Place *pixels_place, int64_t width, int64_t height, int64_t format_word,
                                    Glue_Place *encoded_place, Glue_Place *arena_place, Modus_Error_Record *error) {
  const int64_t operation = STB_IMAGE_WRITE_EXPORT_ENCODE;
  Glue_Place pixels = glue_place_read(pixels_place);
  Glue_Place encoded = glue_place_read(encoded_place);
  Glue_Place arena = glue_place_read(arena_place);
  if (!glue_place_valid(pixels))
    return stb_image_write_refuse_place(error, 1, pixels);
  if (pixels.count == 0)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_EMPTY,
                       MODUS_ERROR_UNIT_BYTES, 1, 0, 0, 0);
  if (width < 1 || width > STB_IMAGE_WRITE_DIMENSION_LIMIT)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_OUT_OF_RANGE,
                       MODUS_ERROR_UNIT_NONE, 2, width, STB_IMAGE_WRITE_DIMENSION_LIMIT, 0);
  if (height < 1 || height > STB_IMAGE_WRITE_DIMENSION_LIMIT)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_OUT_OF_RANGE,
                       MODUS_ERROR_UNIT_NONE, 3, height, STB_IMAGE_WRITE_DIMENSION_LIMIT, 0);
  // The module contract gives an enum of one byte in the low byte of its word.
  uint8_t format = (uint8_t)format_word;
  if (format < STB_IMAGE_WRITE_FORMAT_PNG || format > STB_IMAGE_WRITE_FORMAT_TGA)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_BAD_VALUE,
                       MODUS_ERROR_UNIT_NONE, 4, format, STB_IMAGE_WRITE_FORMAT_TGA, 0);
  if (!glue_place_valid(encoded))
    return stb_image_write_refuse_place(error, 5, encoded);
  // Computed: the dimension limit keeps this product below 2^31.
  uint64_t pixel_bytes = (uint64_t)width * (uint64_t)height * STB_IMAGE_WRITE_RGBA_BYTES;
  if (pixels.count < pixel_bytes)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_TOO_SMALL,
                       MODUS_ERROR_UNIT_BYTES, 1, (int64_t)pixels.count, (int64_t)pixel_bytes, 0);
  if (pixels.count > pixel_bytes)
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_TOO_LONG,
                       MODUS_ERROR_UNIT_BYTES, 1, (int64_t)pixels.count, (int64_t)pixel_bytes, 0);
  // Only the PNG compression allocates: BMP and TGA take an empty arena.
  int uses_heap = format == STB_IMAGE_WRITE_FORMAT_PNG;
  Modus_Heap heap;
  if (uses_heap && !glue_heap_open(&heap, arena))
    return stb_image_write_refuse_arena(error, arena);
  const void *source = (const void *)(uintptr_t)pixels.address;
  uint64_t room = glue_append_room(encoded);
  Modus_Answer answer;
  // The first pass counts the bytes of the file, the second writes them. Both
  // passes encode the same pixels with the same settings, so they give the
  // same bytes.
  Stb_Image_Write_Sink counted = {0, 0, 0};
  if (!stb_image_write_pass((Stb_Image_Write_Format)format, (int)width, (int)height, source, &counted)) {
    answer = stb_image_write_refuse_arena(error, arena);
  } else if (counted.count > room) {
    answer = glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation, MODUS_ERROR_KIND_TOO_SMALL,
                         MODUS_ERROR_UNIT_BYTES, 5, (int64_t)room, (int64_t)counted.count, 0);
  } else {
    Stb_Image_Write_Sink written = {glue_append_at(encoded), room, 0};
    if (!stb_image_write_pass((Stb_Image_Write_Format)format, (int)width, (int)height, source, &written)) {
      answer = stb_image_write_refuse_arena(error, arena);
    } else {
      glue_append_count(encoded_place, encoded, written.count);
      answer = glue_success((int64_t)written.count);
    }
  }
  if (uses_heap)
    glue_heap_close(&heap);
  return answer;
}
