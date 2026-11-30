#+build !freestanding
// The test of the module of stb_image: the edges and the refusals first, then
// the primary PNG suite of the stb archive, decoded by the module and by
// core:image/png, and the corrupt PNG suite.
package lexpkgs_tests

import "core:fmt"
import "core:hash"
import "core:image"
import "core:image/png"
import "core:os"
import "core:slice"
import "core:strings"
import "core:testing"
import "modus:contract/call_outcome"
import "modus:contract/errors"
import module "modus:contract/module"

Stb_Image_Info :: struct {
	width:            u32,
	height:           u32,
	channels:         u32,
	bits_per_channel: u32,
}
#assert(size_of(Stb_Image_Info) == 16)

Stb_Image_Exports :: struct {
	info:   proc "c" (encoded: ^module.Table_Place, info: ^module.Table_Place, error: ^errors.Error_Record) -> Answer,
	decode: proc "c" (encoded: ^module.Table_Place, pixels: ^module.Table_Place, info: ^module.Table_Place, arena: ^module.Table_Place, error: ^errors.Error_Record) -> Answer,
}

stb_image_exports :: proc(loaded: Loaded_Module) -> Stb_Image_Exports {
	return {info = auto_cast export_of(loaded, "stb_image_info"), decode = auto_cast export_of(loaded, "stb_image_decode")}
}

// Plan value: the arena of the decode of an image of the PNG suite (32 by 32
// pixels) and of the drawn image of the test of stb_image_write.
STB_IMAGE_TEST_ARENA_BYTES :: 16 << 20

// The dimension limit of the module (stb_image_conf.h).
STB_IMAGE_TEST_DIMENSION_LIMIT :: 16384

stb_image_decode_bytes :: proc(exports: Stb_Image_Exports, encoded: []u8, capacity: int, arena: []u8) -> (pixels: []u8, info: Stb_Image_Info, answer: Answer, error: errors.Error_Record) {
	pixels = make([]u8, capacity, context.temp_allocator)
	rows: [1]Stb_Image_Info
	encoded_place := place_read(encoded)
	pixels_place := place_append(pixels)
	info_place := place_of_records(rows[:])
	arena_place := place_read(arena)
	answer = exports.decode(&encoded_place, &pixels_place, &info_place, &arena_place, &error)
	if answer.outcome == .Succeeded {
		pixels = pixels[:pixels_place.count]
		info = rows[0]
	} else {
		pixels = pixels[:pixels_place.count]
	}
	return
}

stb_image_info_bytes :: proc(exports: Stb_Image_Exports, encoded: []u8) -> (info: Stb_Image_Info, answer: Answer, error: errors.Error_Record) {
	rows: [1]Stb_Image_Info
	encoded_place := place_read(encoded)
	info_place := place_of_records(rows[:])
	answer = exports.info(&encoded_place, &info_place, &error)
	info = rows[0]
	return
}

stb_image_suite_folder :: proc(part: string) -> string {
	return fmt.tprintf("%s/tests/pngsuite/%s", environment_folder("STB_IMAGE_SOURCE"), part)
}

stb_image_read_suite_file :: proc(t: ^testing.T, part: string, name: string) -> []u8 {
	path := fmt.tprintf("%s/%s", stb_image_suite_folder(part), name)
	data, error := os.read_entire_file(path, context.temp_allocator)
	testing.expectf(t, error == nil, "cannot read %s: %v", path, error)
	return data
}

stb_image_suite_names :: proc(t: ^testing.T, part: string) -> []string {
	entries, error := os.read_all_directory_by_path(stb_image_suite_folder(part), context.temp_allocator)
	testing.expectf(t, error == nil, "cannot read the PNG suite %s: %v", part, error)
	names := make([dynamic]string, context.temp_allocator)
	for entry in entries {
		if strings.has_suffix(entry.name, ".png") {
			append(&names, entry.name)
		}
	}
	slice.sort(names[:])
	return names[:]
}

// A PNG of one IHDR with the dimensions of the test, a correct CRC, and no
// other chunk: stb_image reads its header only.
stb_image_png_with_dimensions :: proc(width: u32, height: u32) -> []u8 {
	data := make([dynamic]u8, context.temp_allocator)
	append(&data, 0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A)
	put_big_endian :: proc(data: ^[dynamic]u8, value: u32) {
		append(data, u8(value >> 24), u8(value >> 16), u8(value >> 8), u8(value))
	}
	put_big_endian(&data, 13)
	chunk_start := len(data)
	append(&data, 'I', 'H', 'D', 'R')
	put_big_endian(&data, width)
	put_big_endian(&data, height)
	append(&data, 8, 0, 0, 0, 0) // 8-bit gray, deflate, no interlace.
	put_big_endian(&data, hash.crc32(data[chunk_start:]))
	append(&data, 0, 0, 0, 0, 'I', 'E', 'N', 'D')
	put_big_endian(&data, hash.crc32(data[len(data) - 4:]))
	return data[:]
}

// The RGBA8 pixels of a decode of core:image/png with alpha added, converted
// as stb_image converts: the high byte of a 16-bit sample. core:image/png
// already expands gray, applies the palette and the tRNS alpha, and with no
// option applies no gamma and no background.
stb_image_reference_rgba :: proc(t: ^testing.T, picture: ^image.Image) -> []u8 {
	count := picture.width * picture.height
	pixels := make([]u8, count * 4, context.temp_allocator)
	if !testing.expectf(t, picture.channels == 4, "core:image/png gives %d channels", picture.channels) {
		return pixels
	}
	source := picture.pixels[:]
	switch picture.depth {
	case 8:
		copy(pixels, source[:count * 4])
	case 16:
		samples := slice.reinterpret([]u16, source[:count * 8])
		for sample, index in samples {
			pixels[index] = u8(sample >> 8)
		}
	case:
		testing.expectf(t, false, "core:image/png gives a depth of %d", picture.depth)
	}
	return pixels
}

@(test)
stb_image_builds_freestanding :: proc(t: ^testing.T) {
	expect_freestanding(t, .Stb_Image)
}

@(test)
stb_image_refuses_bad_arguments :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Stb_Image)
	if !ok {
		return
	}
	defer package_unload(loaded)
	exports := stb_image_exports(loaded)
	info_operation := export_number(loaded, "stb_image_info")
	decode_operation := export_number(loaded, "stb_image_decode")
	arena := make([]u8, STB_IMAGE_TEST_ARENA_BYTES)
	defer delete(arena)
	good := stb_image_read_suite_file(t, "primary", "basn6a08.png")
	needed := 32 * 32 * 4

	// An empty input.
	_, _, answer, error := stb_image_decode_bytes(exports, good[:0], needed, arena)
	expect_refusal(t, answer, error, .Argument_Refused, .Empty, 1, decode_operation)
	_, answer, error = stb_image_info_bytes(exports, good[:0])
	expect_refusal(t, answer, error, .Argument_Refused, .Empty, 1, info_operation)

	// A cut PNG: its last chunk runs past the end.
	_, _, answer, error = stb_image_decode_bytes(exports, good[:len(good) / 2], needed, arena)
	expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 1, decode_operation)
	_, answer, error = stb_image_info_bytes(exports, good[:len(good) / 2])
	expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 1, info_operation)

	// Bytes that are no image.
	text := transmute([]u8)string("these bytes are a sentence and no image of any format")
	_, _, answer, error = stb_image_decode_bytes(exports, text, needed, arena)
	expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 1, decode_operation)
	_, answer, error = stb_image_info_bytes(exports, text)
	expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 1, info_operation)

	// An output too small: no byte, no row, and the record names the bytes needed.
	pixels, _, small_answer, small_error := stb_image_decode_bytes(exports, good, needed - 1, arena)
	expect_refusal(t, small_answer, small_error, .Budget_Or_Capacity_Exhausted, .Too_Small, 2, decode_operation)
	testing.expect_value(t, small_error.value, i64(needed - 1))
	testing.expect_value(t, small_error.limit, i64(needed))
	testing.expect_value(t, len(pixels), 0)

	// An arena of no byte, and an arena too small for the inflate of the image.
	_, _, answer, error = stb_image_decode_bytes(exports, good, needed, arena[:0])
	expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Full, 4, decode_operation)
	pixels, _, answer, error = stb_image_decode_bytes(exports, good, needed, arena[:4096])
	expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Full, 4, decode_operation)
	testing.expect_value(t, error.value, 4096)
	testing.expect_value(t, len(pixels), 0)

	// Dimensions past the limit: stb_image refuses the PNG header itself.
	_, answer, error = stb_image_info_bytes(exports, stb_image_png_with_dimensions(STB_IMAGE_TEST_DIMENSION_LIMIT + 1, 1))
	expect_refusal(t, answer, error, .Argument_Refused, .Out_Of_Range, 1, info_operation)
	testing.expect_value(t, error.limit, i64(STB_IMAGE_TEST_DIMENSION_LIMIT))
	_, _, answer, error = stb_image_decode_bytes(exports, stb_image_png_with_dimensions(1, STB_IMAGE_TEST_DIMENSION_LIMIT + 1), 16, arena)
	expect_refusal(t, answer, error, .Argument_Refused, .Out_Of_Range, 1, decode_operation)
	at_limit, at_limit_answer, _ := stb_image_info_bytes(exports, stb_image_png_with_dimensions(STB_IMAGE_TEST_DIMENSION_LIMIT, 1))
	testing.expect_value(t, at_limit_answer.outcome, call_outcome.Call_Outcome.Succeeded)
	testing.expect_value(t, at_limit.width, u32(STB_IMAGE_TEST_DIMENSION_LIMIT))

	// The header of a BMP passes stbi_info with any width: the glue refuses it
	// and names the width.
	bmp := make([]u8, 54, context.temp_allocator)
	bmp[0], bmp[1] = 'B', 'M'
	(^u32le)(&bmp[2])^ = 54
	(^u32le)(&bmp[10])^ = 54
	(^u32le)(&bmp[14])^ = 40
	(^i32le)(&bmp[18])^ = 20000
	(^i32le)(&bmp[22])^ = 1
	(^u16le)(&bmp[26])^ = 1
	(^u16le)(&bmp[28])^ = 24
	_, answer, error = stb_image_info_bytes(exports, bmp)
	expect_refusal(t, answer, error, .Argument_Refused, .Out_Of_Range, 1, info_operation)
	testing.expect_value(t, error.value, 20000)
	testing.expect_value(t, error.limit, i64(STB_IMAGE_TEST_DIMENSION_LIMIT))

	// A place with no address and a capacity names no memory.
	encoded_place := place_read(good)
	no_memory := module.Table_Place{0, 0, 16}
	rows: [1]Stb_Image_Info
	info_place := place_of_records(rows[:])
	arena_place := place_read(arena)
	answer = exports.decode(&encoded_place, &no_memory, &info_place, &arena_place, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Bad_Address, 2, decode_operation)
}

@(test)
stb_image_decodes_the_primary_png_suite :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Stb_Image)
	if !ok {
		return
	}
	defer package_unload(loaded)
	exports := stb_image_exports(loaded)
	arena := make([]u8, STB_IMAGE_TEST_ARENA_BYTES)
	defer delete(arena)
	names := stb_image_suite_names(t, "primary")
	testing.expect(t, len(names) > 50, "the primary PNG suite has its files")
	compared := 0
	for name in names {
		encoded := stb_image_read_suite_file(t, "primary", name)
		picture, load_error := png.load_from_bytes(encoded, {.alpha_add_if_missing}, context.temp_allocator)
		if !testing.expectf(t, load_error == nil, "%s: core:image/png refuses the file: %v", name, load_error) {
			continue
		}
		expected := stb_image_reference_rgba(t, picture)
		header, header_answer, header_error := stb_image_info_bytes(exports, encoded)
		testing.expectf(t, header_answer.outcome == .Succeeded && header.width == u32(picture.width) && header.height == u32(picture.height), "%s: the info gives %v %v %v", name, header_answer, header, header_error)
		pixels, info, answer, error := stb_image_decode_bytes(exports, encoded, len(expected), arena)
		if !testing.expectf(t, answer.outcome == .Succeeded && answer.value == i64(len(expected)), "%s: the decode gives %v %v", name, answer, error) {
			continue
		}
		testing.expectf(t, info == header, "%s: the decode gives the row %v, the info %v", name, info, header)
		mismatch := -1
		for index in 0 ..< len(expected) {
			if pixels[index] != expected[index] {
				mismatch = index
				break
			}
		}
		if testing.expectf(t, mismatch < 0, "%s: the byte %d of the pixels is %d, core:image/png gives %d", name, mismatch, pixels[max(mismatch, 0)], expected[max(mismatch, 0)]) {
			compared += 1
		}
	}
	testing.expect_value(t, compared, len(names))
	fmt.printfln("stb_image: %d PNG files of the primary suite equal the decode of core:image/png", compared)
}

@(test)
stb_image_refuses_the_corrupt_png_suite :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Stb_Image)
	if !ok {
		return
	}
	defer package_unload(loaded)
	exports := stb_image_exports(loaded)
	decode_operation := export_number(loaded, "stb_image_decode")
	arena := make([]u8, STB_IMAGE_TEST_ARENA_BYTES)
	defer delete(arena)
	// stb_image reads no CRC: the CRC check of the glue refuses xcsn0g01 (a
	// wrong IDAT CRC) and xhdn0g08 (a wrong IHDR CRC), which stb_image decodes.
	names := stb_image_suite_names(t, "corrupt")
	testing.expect(t, len(names) > 10, "the corrupt PNG suite has its files")
	for name in names {
		encoded := stb_image_read_suite_file(t, "corrupt", name)
		pixels, _, answer, error := stb_image_decode_bytes(exports, encoded, 1 << 16, arena)
		if !expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 1, decode_operation) {
			fmt.printfln("stb_image: %s is not refused as damaged", name)
		}
		testing.expectf(t, len(pixels) == 0, "%s: the refused decode writes no byte", name)
	}
}
