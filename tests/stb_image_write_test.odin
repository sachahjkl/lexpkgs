#+build !freestanding
// The test of the module of stb_image_write: the edges and the refusals
// first, then an image that the test draws, encoded as PNG, BMP and TGA, and
// decoded by core:image/png and by the module of stb_image.
package lexpkgs_tests

import "core:image/png"
import "core:testing"
import "modus:contract/call_outcome"
import "modus:contract/errors"
import module "modus:contract/module"

Stb_Image_Write_Format :: enum i64 {
	Png = 1,
	Bmp = 2,
	Tga = 3,
}

Stb_Image_Write_Exports :: struct {
	encode: proc "c" (pixels: ^module.Table_Place, width: i64, height: i64, format: Stb_Image_Write_Format, encoded: ^module.Table_Place, arena: ^module.Table_Place, error: ^errors.Error_Record) -> Answer,
}

stb_image_write_exports :: proc(loaded: Loaded_Module) -> Stb_Image_Write_Exports {
	return {encode = auto_cast export_of(loaded, "stb_image_write_encode")}
}

// Plan value: the arena of the PNG compression of the drawn image (a hash
// table of 128 KiB and the compressed rows).
STB_IMAGE_WRITE_TEST_ARENA_BYTES :: 8 << 20

// The dimension limit of the module (stb_image_write_conf.h).
STB_IMAGE_WRITE_TEST_DIMENSION_LIMIT :: 16384

// The drawn image: odd dimensions, so the rows of BMP need padding, with
// gradients in each color channel and an alpha that goes from 0 to 255.
STB_IMAGE_WRITE_TEST_WIDTH :: 67
STB_IMAGE_WRITE_TEST_HEIGHT :: 45

stb_image_write_draw :: proc() -> []u8 {
	width :: STB_IMAGE_WRITE_TEST_WIDTH
	height :: STB_IMAGE_WRITE_TEST_HEIGHT
	pixels := make([]u8, width * height * 4, context.temp_allocator)
	for y in 0 ..< height {
		for x in 0 ..< width {
			pixel := pixels[(y * width + x) * 4:]
			pixel[0] = u8(x * 255 / (width - 1))
			pixel[1] = u8(y * 255 / (height - 1))
			pixel[2] = u8((x * 7 + y * 13) & 0xFF)
			pixel[3] = u8(((x + y) * 255) / (width + height - 2))
		}
	}
	return pixels
}

stb_image_write_encode_bytes :: proc(exports: Stb_Image_Write_Exports, pixels: []u8, width: i64, height: i64, format: Stb_Image_Write_Format, capacity: int, arena: []u8) -> (encoded: []u8, answer: Answer, error: errors.Error_Record) {
	encoded = make([]u8, capacity, context.temp_allocator)
	pixels_place := place_read(pixels)
	encoded_place := place_append(encoded)
	arena_place := place_read(arena)
	answer = exports.encode(&pixels_place, width, height, format, &encoded_place, &arena_place, &error)
	encoded = encoded[:encoded_place.count]
	return
}

@(test)
stb_image_write_builds_freestanding :: proc(t: ^testing.T) {
	expect_freestanding(t, .Stb_Image_Write)
}

@(test)
stb_image_write_refuses_bad_arguments :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Stb_Image_Write)
	if !ok {
		return
	}
	defer package_unload(loaded)
	exports := stb_image_write_exports(loaded)
	operation := export_number(loaded, "stb_image_write_encode")
	arena := make([]u8, STB_IMAGE_WRITE_TEST_ARENA_BYTES)
	defer delete(arena)
	pixels := stb_image_write_draw()
	width := i64(STB_IMAGE_WRITE_TEST_WIDTH)
	height := i64(STB_IMAGE_WRITE_TEST_HEIGHT)
	capacity := len(pixels) * 2 + 1024

	// Empty pixels.
	_, answer, error := stb_image_write_encode_bytes(exports, pixels[:0], width, height, .Png, capacity, arena)
	expect_refusal(t, answer, error, .Argument_Refused, .Empty, 1, operation)

	// Dimensions out of range.
	_, answer, error = stb_image_write_encode_bytes(exports, pixels, 0, height, .Png, capacity, arena)
	expect_refusal(t, answer, error, .Argument_Refused, .Out_Of_Range, 2, operation)
	_, answer, error = stb_image_write_encode_bytes(exports, pixels, STB_IMAGE_WRITE_TEST_DIMENSION_LIMIT + 1, 1, .Bmp, capacity, arena)
	expect_refusal(t, answer, error, .Argument_Refused, .Out_Of_Range, 2, operation)
	testing.expect_value(t, error.value, i64(STB_IMAGE_WRITE_TEST_DIMENSION_LIMIT + 1))
	testing.expect_value(t, error.limit, i64(STB_IMAGE_WRITE_TEST_DIMENSION_LIMIT))
	_, answer, error = stb_image_write_encode_bytes(exports, pixels, 1, STB_IMAGE_WRITE_TEST_DIMENSION_LIMIT + 1, .Tga, capacity, arena)
	expect_refusal(t, answer, error, .Argument_Refused, .Out_Of_Range, 3, operation)

	// Words that name no member of Image_Format.
	_, answer, error = stb_image_write_encode_bytes(exports, pixels, width, height, Stb_Image_Write_Format(0), capacity, arena)
	expect_refusal(t, answer, error, .Argument_Refused, .Bad_Value, 4, operation)
	_, answer, error = stb_image_write_encode_bytes(exports, pixels, width, height, Stb_Image_Write_Format(9), capacity, arena)
	expect_refusal(t, answer, error, .Argument_Refused, .Bad_Value, 4, operation)
	testing.expect_value(t, error.value, 9)
	testing.expect_value(t, error.limit, i64(Stb_Image_Write_Format.Tga))

	// Pixels that do not match the dimensions.
	_, answer, error = stb_image_write_encode_bytes(exports, pixels[:len(pixels) - 4], width, height, .Png, capacity, arena)
	expect_refusal(t, answer, error, .Argument_Refused, .Too_Small, 1, operation)
	testing.expect_value(t, error.limit, i64(len(pixels)))
	_, answer, error = stb_image_write_encode_bytes(exports, pixels, width, height - 1, .Png, capacity, arena)
	expect_refusal(t, answer, error, .Argument_Refused, .Too_Long, 1, operation)

	// An output too small in each format: no byte changes, and the record names
	// the length of the file.
	for format in Stb_Image_Write_Format {
		whole, whole_answer, _ := stb_image_write_encode_bytes(exports, pixels, width, height, format, capacity, arena)
		testing.expect_value(t, whole_answer.outcome, call_outcome.Call_Outcome.Succeeded)
		small := make([]u8, len(whole) - 1, context.temp_allocator)
		for &value in small {
			value = 0xA5
		}
		pixels_place := place_read(pixels)
		small_place := place_append(small)
		arena_place := place_read(arena)
		small_error: errors.Error_Record
		small_answer := exports.encode(&pixels_place, width, height, format, &small_place, &arena_place, &small_error)
		expect_refusal(t, small_answer, small_error, .Budget_Or_Capacity_Exhausted, .Too_Small, 5, operation)
		testing.expect_value(t, small_error.value, i64(len(small)))
		testing.expect_value(t, small_error.limit, i64(len(whole)))
		testing.expect_value(t, small_place.count, 0)
		unchanged := true
		for value in small {
			unchanged &&= value == 0xA5
		}
		testing.expectf(t, unchanged, "%v: a refused encode changes no byte of the output", format)
	}

	// An arena of no byte and an arena too small for the PNG compression. BMP
	// and TGA allocate nothing.
	_, answer, error = stb_image_write_encode_bytes(exports, pixels, width, height, .Png, capacity, arena[:0])
	expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Full, 6, operation)
	encoded: []u8
	encoded, answer, error = stb_image_write_encode_bytes(exports, pixels, width, height, .Png, capacity, arena[:4096])
	expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Full, 6, operation)
	testing.expect_value(t, error.value, 4096)
	testing.expect_value(t, len(encoded), 0)
	_, answer, _ = stb_image_write_encode_bytes(exports, pixels, width, height, .Bmp, capacity, arena[:0])
	testing.expect_value(t, answer.outcome, call_outcome.Call_Outcome.Succeeded)

	// A place with no address and a capacity names no memory.
	pixels_place := place_read(pixels)
	no_memory := module.Table_Place{0, 0, 16}
	arena_place := place_read(arena)
	answer = exports.encode(&pixels_place, width, height, .Png, &no_memory, &arena_place, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Bad_Address, 5, operation)
}

@(test)
stb_image_write_round_trips_a_drawn_image :: proc(t: ^testing.T) {
	writer, writer_ok := package_load(t, .Stb_Image_Write)
	if !writer_ok {
		return
	}
	defer package_unload(writer)
	reader, reader_ok := package_load(t, .Stb_Image)
	if !reader_ok {
		return
	}
	defer package_unload(reader)
	write_exports := stb_image_write_exports(writer)
	read_exports := stb_image_exports(reader)
	arena := make([]u8, STB_IMAGE_TEST_ARENA_BYTES)
	defer delete(arena)
	pixels := stb_image_write_draw()
	width :: STB_IMAGE_WRITE_TEST_WIDTH
	height :: STB_IMAGE_WRITE_TEST_HEIGHT

	// With 4 components, stb_image_write keeps the 4 channels in each format:
	// PNG as RGBA8, BMP as 32 bits with an alpha mask (BITMAPV4HEADER), and
	// TGA as 32 bits with 8 bits of alpha. So each decode gives the drawn
	// pixels exactly.
	for format in Stb_Image_Write_Format {
		encoded, answer, error := stb_image_write_encode_bytes(write_exports, pixels, width, height, format, len(pixels) * 2 + 1024, arena)
		if !testing.expectf(t, answer.outcome == .Succeeded && answer.value == i64(len(encoded)), "%v: the encode gives %v %v", format, answer, error) {
			continue
		}
		decoded, info, decode_answer, decode_error := stb_image_decode_bytes(read_exports, encoded, len(pixels), arena)
		if !testing.expectf(t, decode_answer.outcome == .Succeeded, "%v: the decode of stb_image gives %v %v", format, decode_answer, decode_error) {
			continue
		}
		testing.expect_value(t, info, Stb_Image_Info{width, height, 4, 8})
		testing.expectf(t, string(decoded) == string(pixels), "%v: stb_image decodes the drawn pixels", format)

		if format == .Png {
			picture, load_error := png.load_from_bytes(encoded, {}, context.temp_allocator)
			if testing.expectf(t, load_error == nil, "core:image/png refuses the PNG: %v", load_error) {
				testing.expect_value(t, picture.width, width)
				testing.expect_value(t, picture.height, height)
				testing.expect_value(t, picture.channels, 4)
				testing.expect_value(t, picture.depth, 8)
				testing.expect(t, string(picture.pixels[:]) == string(pixels), "core:image/png decodes the drawn pixels")
			}
		}
	}
}
