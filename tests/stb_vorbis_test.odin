#+build !freestanding
// The test of the module of stb_vorbis: the edges and the refusals first,
// then a sound of the freedesktop sound theme, compared with its
// identification header and with the decode of libvorbis.
package lexpkgs_tests

import "core:encoding/endian"
import "core:fmt"
import "core:os"
import "core:testing"
import "modus:contract/call_outcome"
import "modus:contract/errors"
import module "modus:contract/module"

// The codes of stb_vorbis that the test reads: the values of enum
// STBVorbisError of stb_vorbis.c.
Stb_Vorbis_Error :: enum i64 {
	Out_Of_Memory             = 3,
	Unexpected_End            = 10,
	Missing_Capture_Pattern   = 30,
	Invalid_First_Page        = 34,
}

Stb_Vorbis_Stream_Info :: struct {
	channels:     u32,
	sample_rate:  u32,
	frames:       u64,
	frames_known: u8,
	reserved:     [7]u8,
}
#assert(size_of(Stb_Vorbis_Stream_Info) == 24)

Stb_Vorbis_Exports :: struct {
	read_info: proc "c" (stream: ^module.Table_Place, info: ^module.Table_Place, arena: ^module.Table_Place, error: ^errors.Error_Record) -> Answer,
	decode:    proc "c" (stream: ^module.Table_Place, samples: ^module.Table_Place, info: ^module.Table_Place, arena: ^module.Table_Place, error: ^errors.Error_Record) -> Answer,
}

stb_vorbis_exports :: proc(loaded: Loaded_Module) -> Stb_Vorbis_Exports {
	return {
		read_info = auto_cast export_of(loaded, "stb_vorbis_read_info"),
		decode = auto_cast export_of(loaded, "stb_vorbis_decode"),
	}
}

// Plan value: an arena for the decoder of a stream of the sound theme. The
// test finds the smallest arena itself.
STB_VORBIS_TEST_ARENA_BYTES :: 4 << 20

// Plan value: the largest difference of one sample between stb_vorbis and
// libvorbis, and the largest mean difference, in units of a 16-bit sample.
// Two decoders of one stream compute the same transform in float, with other
// orders of operations and other roundings to 16 bits, so a sample can differ
// in its last bit. The bell measures 1 and 0.0004; the bounds keep one unit
// of margin for each decoder, and stay far below a real part of the signal.
STB_VORBIS_TEST_SAMPLE_DIFFERENCE_LIMIT :: 2
STB_VORBIS_TEST_MEAN_DIFFERENCE_LIMIT :: 0.01

stb_vorbis_test_sound :: proc(t: ^testing.T) -> (stream: []u8, reference: []u8, ok: bool) {
	sound_path := os.get_env("LEXPKGS_TEST_SOUND", context.temp_allocator)
	samples_path := os.get_env("LEXPKGS_TEST_SOUND_SAMPLES", context.temp_allocator)
	if !testing.expect(t, sound_path != "" && samples_path != "", "the environment names no LEXPKGS_TEST_SOUND: enter the shell of the flake") {
		return
	}
	stream_error, reference_error: os.Error
	stream, stream_error = os.read_entire_file(sound_path, context.temp_allocator)
	reference, reference_error = os.read_entire_file(samples_path, context.temp_allocator)
	ok = testing.expectf(t, stream_error == nil && reference_error == nil, "cannot read the sound: %v %v", stream_error, reference_error)
	return
}

stb_vorbis_read :: proc(exports: Stb_Vorbis_Exports, stream: []u8, arena: []u8) -> (info: Stb_Vorbis_Stream_Info, answer: Answer, error: errors.Error_Record) {
	rows: [1]Stb_Vorbis_Stream_Info
	stream_place := place_read(stream)
	info_place := place_of_records(rows[:])
	arena_place := place_read(arena)
	answer = exports.read_info(&stream_place, &info_place, &arena_place, &error)
	info = rows[0]
	return
}

stb_vorbis_decode_bytes :: proc(exports: Stb_Vorbis_Exports, stream: []u8, capacity: int, arena: []u8) -> (samples: []u8, info: Stb_Vorbis_Stream_Info, answer: Answer, error: errors.Error_Record) {
	samples = make([]u8, capacity, context.temp_allocator)
	rows: [1]Stb_Vorbis_Stream_Info
	stream_place := place_read(stream)
	samples_place := place_append(samples)
	info_place := place_of_records(rows[:])
	arena_place := place_read(arena)
	answer = exports.decode(&stream_place, &samples_place, &info_place, &arena_place, &error)
	samples = samples[:samples_place.count]
	info = rows[0]
	return
}

// The CRC of an Ogg page (RFC 3533, section 6): the polynomial 0x04c11db7,
// with no reflection, over the page with a CRC field of zero.
stb_vorbis_ogg_crc :: proc(page: []u8) -> u32 {
	crc: u32
	for byte in page {
		crc ~= u32(byte) << 24
		for _ in 0 ..< 8 {
			crc = (crc << 1) ~ (0x04c11db7 if crc & 0x8000_0000 != 0 else 0)
		}
	}
	return crc
}

// One Ogg page that begins a stream of Opus: a whole Ogg stream whose first
// packet is no Vorbis identification header.
stb_vorbis_opus_page :: proc() -> []u8 {
	head := [19]u8{'O', 'p', 'u', 's', 'H', 'e', 'a', 'd', 1, 2, 0x38, 0x01, 0x80, 0xbb, 0, 0, 0, 0, 0}
	page := make([]u8, 27 + 1 + len(head), context.temp_allocator)
	copy(page, "OggS")
	page[5] = 0x02 // The first page of its stream.
	endian.put_u32(page[14:18], .Little, 0x6d6f_6475)
	page[26] = 1
	page[27] = u8(len(head))
	copy(page[28:], head[:])
	endian.put_u32(page[22:26], .Little, stb_vorbis_ogg_crc(page))
	return page
}

@(test)
stb_vorbis_builds_freestanding :: proc(t: ^testing.T) {
	expect_freestanding(t, .Stb_Vorbis)
}

@(test)
stb_vorbis_refuses_bad_arguments :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Stb_Vorbis)
	if !ok {
		return
	}
	defer package_unload(loaded)
	stream, reference, sound_ok := stb_vorbis_test_sound(t)
	if !sound_ok {
		return
	}
	exports := stb_vorbis_exports(loaded)
	read_info := export_number(loaded, "stb_vorbis_read_info")
	decode := export_number(loaded, "stb_vorbis_decode")
	arena := make([]u8, STB_VORBIS_TEST_ARENA_BYTES)
	defer delete(arena)

	// An empty stream.
	_, answer, error := stb_vorbis_read(exports, stream[:0], arena)
	expect_refusal(t, answer, error, .Argument_Refused, .Empty, 1, read_info)
	_, _, answer, error = stb_vorbis_decode_bytes(exports, stream[:0], 64, arena)
	expect_refusal(t, answer, error, .Argument_Refused, .Empty, 1, decode)

	// A stream cut in its headers, and a stream cut in its audio pages.
	_, answer, error = stb_vorbis_read(exports, stream[:100], arena)
	expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 1, read_info)
	testing.expect_value(t, error.found, i64(Stb_Vorbis_Error.Unexpected_End))
	cut := stream[:len(stream) - 1000]
	_, answer, error = stb_vorbis_read(exports, cut, arena)
	expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 1, read_info)
	testing.expect_value(t, error.found, i64(Stb_Vorbis_Error.Unexpected_End))
	samples, _, cut_answer, cut_error := stb_vorbis_decode_bytes(exports, cut, len(reference), arena)
	expect_refusal(t, cut_answer, cut_error, .Data_Damaged, .Damaged, 1, decode)
	testing.expect_value(t, cut_error.found, i64(Stb_Vorbis_Error.Unexpected_End))
	testing.expect_value(t, len(samples), 0)

	// Bytes that are not Ogg.
	text := transmute([]u8)string("modus reads Ogg Vorbis streams, and this text is not one of them.")
	_, answer, error = stb_vorbis_read(exports, text, arena)
	expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 1, read_info)
	testing.expect_value(t, error.found, i64(Stb_Vorbis_Error.Missing_Capture_Pattern))

	// A whole Ogg stream of Opus.
	_, answer, error = stb_vorbis_read(exports, stb_vorbis_opus_page(), arena)
	expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 1, read_info)
	testing.expect_value(t, error.found, i64(Stb_Vorbis_Error.Invalid_First_Page))

	// An output too small: no byte is written, and the record names the bytes
	// of the whole decode.
	samples, _, answer, error = stb_vorbis_decode_bytes(exports, stream, len(reference) - 2, arena)
	expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Too_Small, 2, decode)
	testing.expect_value(t, error.value, i64(len(reference) - 2))
	testing.expect_value(t, error.limit, i64(len(reference)))
	testing.expect_value(t, len(samples), 0)

	// An arena of no byte, and an arena too small for the decoder.
	_, answer, error = stb_vorbis_read(exports, stream, arena[:0])
	expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Full, 3, read_info)
	_, answer, error = stb_vorbis_read(exports, stream, arena[:4096])
	expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Full, 3, read_info)
	testing.expect_value(t, error.value, 4096)
	testing.expect_value(t, error.found, i64(Stb_Vorbis_Error.Out_Of_Memory))
	_, _, answer, error = stb_vorbis_decode_bytes(exports, stream, len(reference), arena[:4096])
	expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Full, 4, decode)
	testing.expect_value(t, error.found, i64(Stb_Vorbis_Error.Out_Of_Memory))

	// A place with no address and a capacity names no memory.
	stream_place := place_read(stream)
	no_memory := module.Table_Place{0, 0, 16}
	rows: [1]Stb_Vorbis_Stream_Info
	info_place := place_of_records(rows[:])
	arena_place := place_read(arena)
	answer = exports.decode(&stream_place, &no_memory, &info_place, &arena_place, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Bad_Address, 2, decode)
}

// The smallest arena that opens the stream also decodes it: stb_vorbis
// checks at the open that its arena holds the temporary memory of a frame.
@(test)
stb_vorbis_smallest_arena_decodes :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Stb_Vorbis)
	if !ok {
		return
	}
	defer package_unload(loaded)
	stream, reference, sound_ok := stb_vorbis_test_sound(t)
	if !sound_ok {
		return
	}
	exports := stb_vorbis_exports(loaded)
	arena := make([]u8, STB_VORBIS_TEST_ARENA_BYTES)
	defer delete(arena)
	low, high := 0, len(arena)
	for low + 1 < high {
		middle := (low + high) / 2
		_, answer, error := stb_vorbis_read(exports, stream, arena[:middle])
		if answer.outcome == .Succeeded {
			high = middle
		} else {
			testing.expect_value(t, errors.Kind(error.kind), errors.Kind.Full)
			low = middle
		}
	}
	fmt.printfln("stb_vorbis: the smallest arena of the sound is %d bytes", high)
	_, info, answer, error := stb_vorbis_decode_bytes(exports, stream, len(reference), arena[:high])
	testing.expectf(t, answer.outcome == .Succeeded && answer.value == i64(len(reference)), "the decode in the smallest arena gives %v %v", answer, error)
	testing.expect_value(t, info.frames, u64(len(reference)) / u64(2 * info.channels))
	_, _, answer, error = stb_vorbis_decode_bytes(exports, stream, len(reference), arena[:high - 1])
	expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Full, 4, export_number(loaded, "stb_vorbis_decode"))
}

@(test)
stb_vorbis_decodes_a_real_sound :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Stb_Vorbis)
	if !ok {
		return
	}
	defer package_unload(loaded)
	stream, reference, sound_ok := stb_vorbis_test_sound(t)
	if !sound_ok {
		return
	}
	exports := stb_vorbis_exports(loaded)
	arena := make([]u8, STB_VORBIS_TEST_ARENA_BYTES)
	defer delete(arena)

	// The identification header of the first Ogg page (RFC 3533, section 6;
	// Vorbis I specification, section 4.2.2): the page header of 27 bytes,
	// its segment table, then the packet "\x01vorbis", the version, the
	// channels and the sample rate.
	if !testing.expect(t, len(stream) > 58 && string(stream[:4]) == "OggS", "the sound begins with an Ogg page") {
		return
	}
	packet := stream[27 + int(stream[26]):]
	if !testing.expect(t, packet[0] == 1 && string(packet[1:7]) == "vorbis", "the first packet is a Vorbis identification header") {
		return
	}
	header_channels := u32(packet[11])
	header_rate, _ := endian.get_u32(packet[12:16], .Little)

	info, answer, error := stb_vorbis_read(exports, stream, arena)
	if !testing.expectf(t, answer.outcome == .Succeeded && answer.value == 1, "read_info gives %v %v", answer, error) {
		return
	}
	reference_frames := u64(len(reference)) / u64(2 * header_channels)
	testing.expect_value(t, info.channels, header_channels)
	testing.expect_value(t, info.sample_rate, header_rate)
	testing.expect_value(t, info.frames_known, 1)
	testing.expect_value(t, info.frames, reference_frames)

	// The decode appends after the bytes already in the output.
	prefix :: 6
	output := make([]u8, prefix + len(reference), context.temp_allocator)
	stream_place := place_read(stream)
	samples_place := module.Table_Place{u64(uintptr(raw_data(output))), prefix, u64(len(output))}
	rows: [1]Stb_Vorbis_Stream_Info
	info_place := place_of_records(rows[:])
	arena_place := place_read(arena)
	answer = exports.decode(&stream_place, &samples_place, &info_place, &arena_place, &error)
	if !testing.expectf(t, answer.outcome == .Succeeded && answer.value == i64(len(reference)), "decode gives %v %v", answer, error) {
		return
	}
	testing.expect_value(t, samples_place.count, u64(len(output)))
	testing.expect_value(t, info_place.count, 1)
	testing.expect_value(t, rows[0].channels, header_channels)
	testing.expect_value(t, rows[0].sample_rate, header_rate)
	testing.expect_value(t, rows[0].frames, reference_frames)
	testing.expect_value(t, rows[0].frames_known, 1)

	samples := output[prefix:]
	largest := 0
	total := 0
	for index := 0; index + 1 < len(reference); index += 2 {
		ours, _ := endian.get_i16(samples[index:index + 2], .Little)
		theirs, _ := endian.get_i16(reference[index:index + 2], .Little)
		difference := abs(int(ours) - int(theirs))
		largest = max(largest, difference)
		total += difference
	}
	mean := f64(total) / f64(len(reference) / 2)
	fmt.printfln("stb_vorbis: %d frames of %d channels at %d Hz; largest difference %d, mean difference %.4f", reference_frames, header_channels, header_rate, largest, mean)
	testing.expectf(t, largest <= STB_VORBIS_TEST_SAMPLE_DIFFERENCE_LIMIT, "the largest difference from libvorbis is %d", largest)
	testing.expectf(t, mean <= STB_VORBIS_TEST_MEAN_DIFFERENCE_LIMIT, "the mean difference from libvorbis is %f", mean)

	// A table of no room: the decode writes the samples and counts the row
	// that the caller must lend room for.
	no_rows := module.Table_Place{u64(uintptr(raw_data(rows[:]))), 0, 0}
	samples_place = place_append(output)
	answer = exports.decode(&stream_place, &samples_place, &no_rows, &arena_place, &error)
	testing.expect_value(t, answer.outcome, call_outcome.Call_Outcome.Succeeded)
	testing.expect_value(t, no_rows.count, 1)
}
