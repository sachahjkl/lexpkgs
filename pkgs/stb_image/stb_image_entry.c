// The exports of the module of stb_image 2.30 (src/md/c_packages.md): each
// call reads the image from the bytes that the caller lends, and decodes over
// a heap of the arena that the caller lends, which is empty again at return.
#include "lexpkgs_glue.h"
#include "stb_image_conf.h"
#define STB_IMAGE_IMPLEMENTATION
#include "stb_image.h"

// The number of each export in stb_image.manifest, from 1: the operation of
// its error record.
enum Stb_Image_Export {
  STB_IMAGE_EXPORT_INFO = 1,
  STB_IMAGE_EXPORT_DECODE = 2,
};

// One row of stb_image_info and stb_image_decode (record Info of
// stb_image.manifest). channels and bits_per_channel describe the file; the
// pixels of stb_image_decode always have 4 channels of 8 bits.
typedef struct Stb_Image_Info {
  uint32_t width;
  uint32_t height;
  uint32_t channels;
  uint32_t bits_per_channel;
} Stb_Image_Info;
_Static_assert(sizeof(Stb_Image_Info) == 16U, "Stb_Image_Info size");

// Format property: the bytes of one RGBA8 pixel.
#define STB_IMAGE_RGBA_BYTES 4U

// Format property: stb_image takes the length of its input as an int.
#define STB_IMAGE_INPUT_LIMIT ((uint64_t)INT_MAX)

// Format property: the PNG signature, and the length, type and CRC words
// around the data of each chunk.
static const uint8_t stb_image_png_signature[8] = {0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A};
#define STB_IMAGE_PNG_CHUNK_FRAME 12U

static Modus_Answer stb_image_refuse_place(Modus_Error_Record *error, int64_t operation, int64_t argument,
                                           Glue_Place place) {
  return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_BAD_ADDRESS,
                     MODUS_ERROR_UNIT_BYTES, argument, (int64_t)place.capacity, 0, 0);
}

static Modus_Answer stb_image_refuse_damaged(Modus_Error_Record *error, int64_t operation, int64_t offset) {
  return glue_refuse(error, MODUS_CALL_OUTCOME_DATA_DAMAGED, operation, MODUS_ERROR_KIND_DAMAGED,
                     MODUS_ERROR_UNIT_BYTES, 1, offset, 0, 0);
}

static int stb_image_reason_is(const char *reason, const char *expected) {
  return reason != 0 && strcmp(reason, expected) == 0;
}

// The refusal of a failure of stb_image. stb_image gives a short text and no
// code, so the record carries no code in found. With a dimension limit of
// 16384, "too large" only means a dimension past that limit: the sizes of
// such an image always fit the int sizes of stb_image.
static Modus_Answer stb_image_refuse_failure(Modus_Error_Record *error, int64_t operation, int64_t arena_argument,
                                             Glue_Place arena) {
  const char *reason = stbi_failure_reason();
  if (arena_argument != 0 && stb_image_reason_is(reason, "outofmem"))
    return glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation, MODUS_ERROR_KIND_FULL,
                       MODUS_ERROR_UNIT_BYTES, arena_argument, (int64_t)arena.count, 0, 0);
  if (stb_image_reason_is(reason, "too large"))
    return glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_OUT_OF_RANGE,
                       MODUS_ERROR_UNIT_NONE, 1, 0, STB_IMAGE_DIMENSION_LIMIT, 0);
  return stb_image_refuse_damaged(error, operation, 0);
}

static uint32_t stb_image_read_big_endian(const uint8_t *bytes) {
  return ((uint32_t)bytes[0] << 24) | ((uint32_t)bytes[1] << 16) | ((uint32_t)bytes[2] << 8) | (uint32_t)bytes[3];
}

// stb_image reads no CRC of a PNG chunk, so a chunk that a transfer damaged
// decodes to wrong pixels. This check walks the chunks up to IEND and gives
// the offset of the first chunk that is cut or whose CRC is wrong, or -1 when
// each chunk is whole. Bytes with no PNG signature are not checked here.
static int64_t stb_image_png_damaged_chunk(const uint8_t *bytes, uint64_t count) {
  if (count < sizeof(stb_image_png_signature) || memcmp(bytes, stb_image_png_signature, 8) != 0)
    return -1;
  uint32_t table[256];
  for (uint32_t index = 0; index < 256; index++) {
    uint32_t value = index;
    for (int bit = 0; bit < 8; bit++)
      value = (value & 1U) ? 0xEDB88320U ^ (value >> 1) : value >> 1;
    table[index] = value;
  }
  uint64_t offset = sizeof(stb_image_png_signature);
  while (offset < count) {
    if (count - offset < STB_IMAGE_PNG_CHUNK_FRAME)
      return (int64_t)offset;
    uint64_t length = stb_image_read_big_endian(bytes + offset);
    if (length > count - offset - STB_IMAGE_PNG_CHUNK_FRAME)
      return (int64_t)offset;
    // The CRC covers the type and the data of the chunk.
    const uint8_t *covered = bytes + offset + 4;
    uint32_t crc = 0xFFFFFFFFU;
    for (uint64_t index = 0; index < length + 4; index++)
      crc = table[(crc ^ covered[index]) & 0xFFU] ^ (crc >> 8);
    crc ^= 0xFFFFFFFFU;
    if (crc != stb_image_read_big_endian(covered + 4 + length))
      return (int64_t)offset;
    if (memcmp(covered, "IEND", 4) == 0)
      return -1;
    offset += STB_IMAGE_PNG_CHUNK_FRAME + length;
  }
  // No IEND: the file is cut, even when the image data before the cut is whole.
  return (int64_t)offset;
}

// The header of the image. stbi_info tries each format in turn, and its last
// failure text is "unknown image type", which hides why the PNG reader
// refused a PNG: a PNG goes to the PNG reader alone.
static int stb_image_header(const stbi_uc *bytes, int count, int *width, int *height, int *channels) {
  stbi__context context;
  stbi__start_mem(&context, bytes, count);
  if (stbi__png_test(&context))
    return stbi__png_info(&context, width, height, channels);
  return stbi__info_main(&context, width, height, channels);
}

// The checks that both exports make on the encoded bytes, then the header of
// the image. Gives 1 and the row, or 0 and the refusal in answer.
static int stb_image_read_header(const Glue_Place *encoded_place, Glue_Place *encoded, int64_t operation,
                                 Stb_Image_Info *row, Modus_Answer *answer, Modus_Error_Record *error) {
  *encoded = glue_place_read(encoded_place);
  if (!glue_place_valid(*encoded)) {
    *answer = stb_image_refuse_place(error, operation, 1, *encoded);
    return 0;
  }
  if (encoded->count == 0) {
    *answer = glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_EMPTY,
                          MODUS_ERROR_UNIT_BYTES, 1, 0, 0, 0);
    return 0;
  }
  if (encoded->count > STB_IMAGE_INPUT_LIMIT) {
    *answer = glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_TOO_LONG,
                          MODUS_ERROR_UNIT_BYTES, 1, (int64_t)encoded->count, (int64_t)STB_IMAGE_INPUT_LIMIT, 0);
    return 0;
  }
  const stbi_uc *bytes = (const stbi_uc *)(uintptr_t)encoded->address;
  int64_t damaged = stb_image_png_damaged_chunk(bytes, encoded->count);
  if (damaged >= 0) {
    *answer = stb_image_refuse_damaged(error, operation, damaged);
    return 0;
  }
  // The static state of stb_image keeps the values of the last call.
  stbi__g_failure_reason = 0;
  stbi_set_flip_vertically_on_load(0);
  stbi_set_unpremultiply_on_load(0);
  stbi_convert_iphone_png_to_rgb(0);
  int width = 0, height = 0, channels = 0;
  if (!stb_image_header(bytes, (int)encoded->count, &width, &height, &channels)) {
    *answer = stb_image_refuse_failure(error, operation, 0, (Glue_Place){0, 0, 0});
    return 0;
  }
  // The header of a BMP passes stbi_info without the dimension check that its
  // decode makes: the glue checks each format the same way.
  if (width > STB_IMAGE_DIMENSION_LIMIT || height > STB_IMAGE_DIMENSION_LIMIT) {
    *answer = glue_refuse(error, MODUS_CALL_OUTCOME_ARGUMENT_REFUSED, operation, MODUS_ERROR_KIND_OUT_OF_RANGE,
                          MODUS_ERROR_UNIT_NONE, 1, width > height ? width : height, STB_IMAGE_DIMENSION_LIMIT, 0);
    return 0;
  }
  int sixteen = stbi_is_16_bit_from_memory(bytes, (int)encoded->count);
  *row = (Stb_Image_Info){(uint32_t)width, (uint32_t)height, (uint32_t)channels, sixteen ? 16U : 8U};
  return 1;
}

static void stb_image_append_row(Glue_Place *info_place, Glue_Place info, Stb_Image_Info row) {
  if (glue_append_room(info) >= 1)
    ((Stb_Image_Info *)(uintptr_t)info.address)[info.count] = row;
  glue_append_count(info_place, info, 1);
}

Modus_Answer stb_image_info(const Glue_Place *encoded_place, Glue_Place *info_place, Modus_Error_Record *error) {
  const int64_t operation = STB_IMAGE_EXPORT_INFO;
  Glue_Place info = glue_place_read(info_place);
  if (!glue_place_valid(info))
    return stb_image_refuse_place(error, operation, 2, info);
  Glue_Place encoded;
  Stb_Image_Info row;
  Modus_Answer answer;
  if (!stb_image_read_header(encoded_place, &encoded, operation, &row, &answer, error))
    return answer;
  stb_image_append_row(info_place, info, row);
  return glue_success(1);
}

Modus_Answer stb_image_decode(const Glue_Place *encoded_place, Glue_Place *pixels_place, Glue_Place *info_place,
                              Glue_Place *arena_place, Modus_Error_Record *error) {
  const int64_t operation = STB_IMAGE_EXPORT_DECODE;
  Glue_Place pixels = glue_place_read(pixels_place);
  Glue_Place info = glue_place_read(info_place);
  Glue_Place arena = glue_place_read(arena_place);
  if (!glue_place_valid(pixels))
    return stb_image_refuse_place(error, operation, 2, pixels);
  if (!glue_place_valid(info))
    return stb_image_refuse_place(error, operation, 3, info);
  Glue_Place encoded;
  Stb_Image_Info row;
  Modus_Answer answer;
  if (!stb_image_read_header(encoded_place, &encoded, operation, &row, &answer, error))
    return answer;
  // Computed: the dimension limit keeps this product below 2^32.
  uint64_t needed = (uint64_t)row.width * row.height * STB_IMAGE_RGBA_BYTES;
  uint64_t room = glue_append_room(pixels);
  if (room < needed)
    return glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation, MODUS_ERROR_KIND_TOO_SMALL,
                       MODUS_ERROR_UNIT_BYTES, 2, (int64_t)room, (int64_t)needed, 0);
  Modus_Heap heap;
  if (!glue_heap_open(&heap, arena))
    return glue_refuse(error, MODUS_CALL_OUTCOME_BUDGET_OR_CAPACITY_EXHAUSTED, operation, MODUS_ERROR_KIND_FULL,
                       MODUS_ERROR_UNIT_BYTES, 4, (int64_t)arena.count, 0, 0);
  int width = 0, height = 0, channels = 0;
  stbi_uc *decoded = stbi_load_from_memory((const stbi_uc *)(uintptr_t)encoded.address, (int)encoded.count, &width,
                                           &height, &channels, STB_IMAGE_RGBA_BYTES);
  if (!decoded) {
    answer = stb_image_refuse_failure(error, operation, 4, arena);
  } else if ((uint32_t)width != row.width || (uint32_t)height != row.height) {
    // The header and the decode read the same bytes: a difference is a fault
    // of the input that the two paths of stb_image read differently.
    answer = stb_image_refuse_damaged(error, operation, 0);
  } else {
    memcpy(glue_append_at(pixels), decoded, (size_t)needed);
    glue_append_count(pixels_place, pixels, needed);
    stb_image_append_row(info_place, info, row);
    answer = glue_success((int64_t)needed);
  }
  if (decoded)
    stbi_image_free(decoded);
  glue_heap_close(&heap);
  return answer;
}
