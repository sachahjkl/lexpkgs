#+build !freestanding
// The test of the module of zstd: the edges and the refusals first, then
// round trips of real content, and frames read by the zstd of the host.
package lexpkgs_tests

import "core:fmt"
import "core:os"
import "core:strings"
import "core:testing"
import "modus:contract/call_outcome"
import "modus:contract/errors"
import module "modus:contract/module"

// The codes of zstd that the test reads: the values of zstd_errors.h.
Zstd_Error :: enum i64 {
	Prefix_Unknown        = 10,
	Checksum_Wrong        = 22,
	Memory_Allocation     = 64,
	Destination_Too_Small = 70,
	Source_Size_Wrong     = 72,
}

Zstd_Frame_Info :: struct {
	content_bytes:      u64,
	has_checksum:       u8,
	content_size_known: u8,
	reserved:           [6]u8,
}
#assert(size_of(Zstd_Frame_Info) == 16)

Zstd_Exports :: struct {
	compress:       proc "c" (content: ^module.Table_Place, frame: ^module.Table_Place, level: i64, arena: ^module.Table_Place, error: ^errors.Error_Record) -> Answer,
	decompress:     proc "c" (frame: ^module.Table_Place, content: ^module.Table_Place, arena: ^module.Table_Place, error: ^errors.Error_Record) -> Answer,
	compress_bound: proc "c" (count: i64, error: ^errors.Error_Record) -> Answer,
	frame_info:     proc "c" (frame: ^module.Table_Place, info: ^module.Table_Place, error: ^errors.Error_Record) -> Answer,
	version_number: proc "c" () -> i64,
}

zstd_exports :: proc(loaded: Loaded_Module) -> Zstd_Exports {
	return {
		compress = auto_cast export_of(loaded, "zstd_compress"),
		decompress = auto_cast export_of(loaded, "zstd_decompress"),
		compress_bound = auto_cast export_of(loaded, "zstd_compress_bound"),
		frame_info = auto_cast export_of(loaded, "zstd_frame_info"),
		version_number = auto_cast export_of(loaded, "zstd_version_number"),
	}
}

// Plan value: the arena of a context of level 19 over content of 1 MiB.
ZSTD_TEST_ARENA_BYTES :: 192 << 20

zstd_compress_bytes :: proc(exports: Zstd_Exports, content: []u8, level: i64, arena: []u8) -> (frame: []u8, answer: Answer, error: errors.Error_Record) {
	bound := exports.compress_bound(i64(len(content)), &error)
	frame = make([]u8, bound.value, context.temp_allocator)
	content_place := place_read(content)
	frame_place := place_append(frame)
	arena_place := place_read(arena)
	answer = exports.compress(&content_place, &frame_place, level, &arena_place, &error)
	if answer.outcome == .Succeeded {
		frame = frame[:frame_place.count]
	}
	return
}

zstd_decompress_bytes :: proc(exports: Zstd_Exports, frame: []u8, capacity: int, arena: []u8) -> (content: []u8, answer: Answer, error: errors.Error_Record) {
	content = make([]u8, capacity, context.temp_allocator)
	frame_place := place_read(frame)
	content_place := place_append(content)
	arena_place := place_read(arena)
	answer = exports.decompress(&frame_place, &content_place, &arena_place, &error)
	if answer.outcome == .Succeeded {
		content = content[:content_place.count]
	}
	return
}

@(test)
zstd_builds_freestanding :: proc(t: ^testing.T) {
	expect_freestanding(t, .Zstd)
}

@(test)
zstd_refuses_bad_arguments :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Zstd)
	if !ok {
		return
	}
	defer package_unload(loaded)
	exports := zstd_exports(loaded)
	compress := export_number(loaded, "zstd_compress")
	decompress := export_number(loaded, "zstd_decompress")
	arena := make([]u8, 64 << 20)
	defer delete(arena)
	content := transmute([]u8)string("modus compresses with the zstd of others")
	frame := make([]u8, 256, context.temp_allocator)

	// An arena of no byte, and an arena too small for a context.
	error: errors.Error_Record
	content_place := place_read(content)
	frame_place := place_append(frame)
	empty_arena := place_read(arena[:0])
	answer := exports.compress(&content_place, &frame_place, 3, &empty_arena, &error)
	expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Full, 4, compress)
	small_arena := place_read(arena[:4096])
	answer = exports.compress(&content_place, &frame_place, 3, &small_arena, &error)
	expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Full, 4, compress)
	testing.expect_value(t, error.value, 4096)
	testing.expect_value(t, frame_place.count, 0)

	// A level out of range.
	arena_place := place_read(arena)
	answer = exports.compress(&content_place, &frame_place, 23, &arena_place, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Out_Of_Range, 3, compress)
	testing.expect_value(t, error.value, 23)
	testing.expect_value(t, error.limit, 22)

	// An output too small: no byte is written, and the record names the bound.
	tiny := place_append(frame[:8])
	answer = exports.compress(&content_place, &tiny, 3, &arena_place, &error)
	expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Too_Small, 2, compress)
	testing.expect_value(t, error.value, 8)
	testing.expect(t, error.limit >= i64(len(content)), "the record names the bytes that the frame needs")
	testing.expect_value(t, tiny.count, 0)

	// A place with no address and a capacity names no memory.
	no_memory := module.Table_Place{0, 0, 16}
	answer = exports.compress(&content_place, &no_memory, 3, &arena_place, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Bad_Address, 2, compress)

	// An empty frame, a cut frame and a wrong magic number.
	good, good_answer, _ := zstd_compress_bytes(exports, content, 3, arena)
	testing.expect_value(t, good_answer.outcome, call_outcome.Call_Outcome.Succeeded)
	_, answer, error = zstd_decompress_bytes(exports, good[:0], 64, arena)
	expect_refusal(t, answer, error, .Argument_Refused, .Empty, 1, decompress)
	_, answer, error = zstd_decompress_bytes(exports, good[:3], 64, arena)
	expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 1, decompress)
	testing.expect_value(t, error.found, i64(Zstd_Error.Source_Size_Wrong))
	wrong := make([]u8, len(good), context.temp_allocator)
	copy(wrong, good)
	wrong[0] ~= 0xff
	_, answer, error = zstd_decompress_bytes(exports, wrong, 64, arena)
	expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 1, decompress)
	testing.expect_value(t, error.found, i64(Zstd_Error.Prefix_Unknown))

	// An output too small for the content names the declared content size.
	_, answer, error = zstd_decompress_bytes(exports, good, len(content) - 1, arena)
	expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Too_Small, 2, decompress)
	testing.expect_value(t, error.limit, i64(len(content)))
	testing.expect_value(t, error.found, i64(Zstd_Error.Destination_Too_Small))

	// A count past the largest content.
	answer = exports.compress_bound(-1, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Out_Of_Range, 1, export_number(loaded, "zstd_compress_bound"))
}

@(test)
zstd_round_trips_real_content :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Zstd)
	if !ok {
		return
	}
	defer package_unload(loaded)
	exports := zstd_exports(loaded)
	testing.expect_value(t, exports.version_number(), i64(10507))
	arena := make([]u8, ZSTD_TEST_ARENA_BYTES)
	defer delete(arena)

	generator := u64(0x5eed_2057)
	random := make([]u8, 300_000, context.temp_allocator)
	for &value in random {
		generator = generator * 6364136223846793005 + 1442695040888963407
		value = u8(generator >> 56)
	}
	// Text that repeats with changes: many matches, over several blocks.
	builder := strings.builder_make(context.temp_allocator)
	for line in 0 ..< 20000 {
		fmt.sbprintf(&builder, "line %d of the record: the value is %d\n", line, (line * 7919) % 1000)
	}
	text := transmute([]u8)strings.to_string(builder)
	repetitive := make([]u8, 1 << 20, context.temp_allocator)
	for &value, index in repetitive {
		value = u8('a' + index % 7)
	}
	Payload :: struct {
		name:    string,
		content: []u8,
	}
	payloads := [?]Payload{{"empty", nil}, {"one byte", transmute([]u8)string("m")}, {"text", text}, {"repetitive", repetitive}, {"random", random}}
	levels := [?]i64{-5, 1, 3, 9, 19}
	for payload in payloads {
		for level in levels {
			frame, answer, error := zstd_compress_bytes(exports, payload.content, level, arena)
			if !testing.expectf(t, answer.outcome == .Succeeded && answer.value == i64(len(frame)), "%s at level %d: compress gives %v %v", payload.name, level, answer, error) {
				continue
			}
			info: [1]Zstd_Frame_Info
			frame_place := place_read(frame)
			info_place := place_of_records(info[:])
			info_answer := exports.frame_info(&frame_place, &info_place, &error)
			testing.expect_value(t, info_answer.value, 1)
			testing.expect_value(t, info[0].content_bytes, u64(len(payload.content)))
			testing.expect_value(t, info[0].has_checksum, 1)
			testing.expect_value(t, info[0].content_size_known, 1)
			content, decompress_answer, decompress_error := zstd_decompress_bytes(exports, frame, len(payload.content), arena)
			testing.expectf(t, decompress_answer.outcome == .Succeeded && string(content) == string(payload.content), "%s at level %d: the round trip gives %v %v", payload.name, level, decompress_answer, decompress_error)
		}
	}

	// A change of one byte of the content: the checksum refuses the frame.
	frame, _, _ := zstd_compress_bytes(exports, text, 3, arena)
	damaged := make([]u8, len(frame), context.temp_allocator)
	copy(damaged, frame)
	damaged[len(damaged) - 1] ~= 0x01
	_, answer, error := zstd_decompress_bytes(exports, damaged, len(text), arena)
	expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 1, export_number(loaded, "zstd_decompress"))
	testing.expect_value(t, error.found, i64(Zstd_Error.Checksum_Wrong))

	// The zstd of the host reads the frames of the module, and the module
	// reads the frames of the zstd of the host.
	temp_base, _ := os.temp_dir(context.temp_allocator)
	work := fmt.tprintf("%s/lexpkgs_zstd_%d", temp_base if temp_base != "" else "/tmp", os.get_pid())
	_ = os.make_directory_all(work)
	defer _ = os.remove_all(work)
	frame_path := fmt.tprintf("%s/module.zst", work)
	testing.expect(t, os.write_entire_file(frame_path, frame) == nil)
	state, host_output, host_error, start_error := os.process_exec({command = {"zstd", "-d", "-c", frame_path}}, context.temp_allocator)
	if testing.expectf(t, start_error == nil && state.success, "the zstd of the host refused the frame: %v %s", start_error, string(host_error)) {
		testing.expect(t, string(host_output) == string(text), "the zstd of the host reads the content of the frame")
	}
	text_path := fmt.tprintf("%s/text", work)
	testing.expect(t, os.write_entire_file(text_path, text) == nil)
	state, host_output, host_error, start_error = os.process_exec({command = {"zstd", "-19", "--check", "-c", text_path}}, context.temp_allocator)
	if testing.expectf(t, start_error == nil && state.success, "the zstd of the host failed: %v %s", start_error, string(host_error)) {
		content, host_answer, _ := zstd_decompress_bytes(exports, host_output, len(text), arena)
		testing.expectf(t, host_answer.outcome == .Succeeded && string(content) == string(text), "the module reads the frame of the host: %v", host_answer)
	}
}
