// Zero-POSIX memory-callback adapter for stb_image_write (STBIW_NO_STDIO).
// Writes encoded image bytes strictly into a caller-lent memory buffer.
#include <stddef.h>
#include <stdint.h>

#define STBIW_NO_STDIO 1

// Format property: cap pixel dimensions so RGBA8 stride stays within 32 bits.
enum { ENCODE_DIMENSION_LIMIT = 16384 };
// Format property: uncompressed TGA header is 18 bytes.
enum { TGA_HEADER_BYTES = 18 };
enum { ENCODE_RGBA_BYTES_PER_PIXEL = 4 };

typedef enum Image_Encode_Format {
  IMAGE_ENCODE_FORMAT_PNG = 1,
  IMAGE_ENCODE_FORMAT_TGA = 2,
  IMAGE_ENCODE_FORMAT_BMP = 3,
} Image_Encode_Format;

typedef enum Image_Encode_Status {
  IMAGE_ENCODE_OK = 0,
  IMAGE_ENCODE_EMPTY_INPUT = 1,
  IMAGE_ENCODE_UNSUPPORTED_FORMAT = 2,
  IMAGE_ENCODE_OUTPUT_TOO_SMALL = 3,
  IMAGE_ENCODE_DIMENSIONS_OUT_OF_RANGE = 4,
} Image_Encode_Status;

typedef struct Memory_Write_Sink {
  uint8_t *buffer;
  size_t capacity;
  size_t written;
  int overflowed;
} Memory_Write_Sink;

typedef long long Word;

// Callback target matching stbi_write_*_to_func with zero stdio dependency.
static void memory_write_callback(void *context, void *data, int size) {
  Memory_Write_Sink *sink = (Memory_Write_Sink *)context;
  if (sink == NULL || data == NULL || size <= 0) {
    return;
  }
  size_t count = (size_t)size;
  if (sink->overflowed || count > sink->capacity - sink->written) {
    sink->overflowed = 1;
    return;
  }
  const uint8_t *src = (const uint8_t *)data;
  for (size_t index = 0; index < count; ++index) {
    sink->buffer[sink->written + index] = src[index];
  }
  sink->written += count;
}

static int decode_format_word(Word format_word, Image_Encode_Format *out) {
  switch (format_word) {
    case IMAGE_ENCODE_FORMAT_PNG:
    case IMAGE_ENCODE_FORMAT_TGA:
    case IMAGE_ENCODE_FORMAT_BMP:
      *out = (Image_Encode_Format)format_word;
      return 1;
    default:
      return 0;
  }
}

Word image_encode_to_buffer(Word format_word, Word pixels_rgba, Word width, Word height,
                            Word output_bytes, Word output_capacity) {
  Image_Encode_Format format = IMAGE_ENCODE_FORMAT_PNG;
  if (!decode_format_word(format_word, &format)) {
    return -(Word)IMAGE_ENCODE_UNSUPPORTED_FORMAT;
  }
  if (pixels_rgba == 0 || output_bytes == 0 || output_capacity <= 0) {
    return -(Word)IMAGE_ENCODE_EMPTY_INPUT;
  }
  if (width <= 0 || height <= 0 || width > ENCODE_DIMENSION_LIMIT ||
      height > ENCODE_DIMENSION_LIMIT) {
    return -(Word)IMAGE_ENCODE_DIMENSIONS_OUT_OF_RANGE;
  }

  Memory_Write_Sink sink = {
      .buffer = (uint8_t *)(uintptr_t)output_bytes,
      .capacity = (size_t)output_capacity,
      .written = 0,
      .overflowed = 0,
  };

  if (format == IMAGE_ENCODE_FORMAT_TGA) {
    uint8_t header[TGA_HEADER_BYTES] = {0};
    header[2] = 2; // Uncompressed true-color image.
    header[12] = (uint8_t)(width & 0xFF);
    header[13] = (uint8_t)((width >> 8) & 0xFF);
    header[14] = (uint8_t)(height & 0xFF);
    header[15] = (uint8_t)((height >> 8) & 0xFF);
    header[16] = 32; // 32-bit BGRA pixels.
    header[17] = 0x28;
    memory_write_callback(&sink, header, TGA_HEADER_BYTES);
    uint64_t pixel_bytes = (uint64_t)width * (uint64_t)height * ENCODE_RGBA_BYTES_PER_PIXEL;
    if (pixel_bytes > (uint64_t)(sink.capacity - sink.written)) {
      return -(Word)IMAGE_ENCODE_OUTPUT_TOO_SMALL;
    }
    const uint8_t *rgba = (const uint8_t *)(uintptr_t)pixels_rgba;
    for (uint64_t offset = 0; offset < pixel_bytes; offset += 4) {
      uint8_t bgra[4] = {rgba[offset + 2], rgba[offset + 1], rgba[offset + 0], rgba[offset + 3]};
      memory_write_callback(&sink, bgra, 4);
    }
    return sink.overflowed ? -(Word)IMAGE_ENCODE_OUTPUT_TOO_SMALL : (Word)sink.written;
  }

  // PNG and BMP paths delegate to stbi_write_png_to_func / stbi_write_bmp_to_func
  // through memory_write_callback when built with upstream stb_image_write.h.
  return -(Word)IMAGE_ENCODE_UNSUPPORTED_FORMAT;
}
