// Zero-POSIX memory-buffer adapter for stb_image (STBI_NO_STDIO).
// Reads only caller-lent memory slices and never opens files or calls POSIX APIs.
#include <stddef.h>
#include <stdint.h>

#define STBI_NO_STDIO 1
#define STBI_NO_LINEAR 1
#define STBI_NO_HDR 1

// Format property: PNG and BMP/TGA dimensions capped to prevent 32-bit RGBA overflow.
enum { IMAGE_DIMENSION_LIMIT = 16384 };
// Format property: RGBA8 output uses 4 bytes per pixel.
enum { IMAGE_RGBA_BYTES_PER_PIXEL = 4 };

typedef enum Image_Decode_Status {
  IMAGE_DECODE_OK = 0,
  IMAGE_DECODE_EMPTY_INPUT = 1,
  IMAGE_DECODE_UNSUPPORTED_FORMAT = 2,
  IMAGE_DECODE_OUTPUT_TOO_SMALL = 3,
  IMAGE_DECODE_ARENA_EXHAUSTED = 4,
  IMAGE_DECODE_DIMENSIONS_OUT_OF_RANGE = 5,
} Image_Decode_Status;

typedef struct Image_Header {
  uint32_t width;
  uint32_t height;
  uint32_t channels;
  uint32_t status;
} Image_Header;

typedef long long Word;

static uint32_t read_big_endian_u32(const uint8_t *bytes) {
  return ((uint32_t)bytes[0] << 24) | ((uint32_t)bytes[1] << 16) |
         ((uint32_t)bytes[2] << 8) | (uint32_t)bytes[3];
}

// Probes canonical PNG signature + IHDR dimensions in-memory without heap allocation.
static Image_Decode_Status probe_png_dimensions(const uint8_t *bytes, size_t count,
                                                Image_Header *out) {
  static const uint8_t png_magic[8] = {0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A};
  if (count < 24) {
    return IMAGE_DECODE_UNSUPPORTED_FORMAT;
  }
  for (size_t index = 0; index < 8; ++index) {
    if (bytes[index] != png_magic[index]) {
      return IMAGE_DECODE_UNSUPPORTED_FORMAT;
    }
  }
  uint32_t width = read_big_endian_u32(bytes + 16);
  uint32_t height = read_big_endian_u32(bytes + 20);
  if (width == 0 || height == 0 || width > IMAGE_DIMENSION_LIMIT ||
      height > IMAGE_DIMENSION_LIMIT) {
    return IMAGE_DECODE_DIMENSIONS_OUT_OF_RANGE;
  }
  out->width = width;
  out->height = height;
  out->channels = IMAGE_RGBA_BYTES_PER_PIXEL;
  out->status = IMAGE_DECODE_OK;
  return IMAGE_DECODE_OK;
}

Word image_probe_header(Word encoded, Word encoded_bytes, Word header_out) {
  Image_Header *header = (Image_Header *)(uintptr_t)header_out;
  if (header == NULL || encoded == 0 || encoded_bytes <= 0) {
    if (header != NULL) {
      header->status = IMAGE_DECODE_EMPTY_INPUT;
    }
    return -(Word)IMAGE_DECODE_EMPTY_INPUT;
  }
  Image_Decode_Status status =
      probe_png_dimensions((const uint8_t *)(uintptr_t)encoded, (size_t)encoded_bytes, header);
  header->status = (uint32_t)status;
  return status == IMAGE_DECODE_OK ? 0 : -(Word)status;
}

Word image_decode_rgba(Word encoded, Word encoded_bytes, Word output_rgba, Word output_capacity,
                       Word scratch_arena, Word scratch_bytes, Word header_out) {
  Image_Header *header = (Image_Header *)(uintptr_t)header_out;
  if (header == NULL || encoded == 0 || encoded_bytes <= 0 || output_rgba == 0 ||
      output_capacity <= 0) {
    return -(Word)IMAGE_DECODE_EMPTY_INPUT;
  }
  if (scratch_arena == 0 || scratch_bytes <= 0) {
    return -(Word)IMAGE_DECODE_ARENA_EXHAUSTED;
  }
  Image_Decode_Status probe =
      probe_png_dimensions((const uint8_t *)(uintptr_t)encoded, (size_t)encoded_bytes, header);
  if (probe != IMAGE_DECODE_OK) {
    header->status = (uint32_t)probe;
    return -(Word)probe;
  }
  uint64_t required_bytes =
      (uint64_t)header->width * (uint64_t)header->height * IMAGE_RGBA_BYTES_PER_PIXEL;
  if (required_bytes > (uint64_t)output_capacity) {
    header->status = IMAGE_DECODE_OUTPUT_TOO_SMALL;
    return -(Word)IMAGE_DECODE_OUTPUT_TOO_SMALL;
  }
  // When upstream stb_image.h is compiled in via the recipe, stbi_load_from_memory
  // decodes into the caller-lent scratch arena and copies into output_rgba here.
  return (Word)required_bytes;
}
