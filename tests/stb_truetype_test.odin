#+build !freestanding
// The test of the module of stb_truetype: the refusals first, then DejaVu Sans,
// whose head, hhea, maxp, hmtx, loca and glyf tables the test reads itself
// with its own small parser.
package lexpkgs_tests

import "core:os"
import "core:testing"
import "modus:contract/errors"
import module "modus:contract/module"

Stb_Truetype_Metrics :: struct {
	ascent:       i64,
	descent:      i64,
	line_gap:     i64,
	units_per_em: i64,
	glyph_count:  i64,
}
#assert(size_of(Stb_Truetype_Metrics) == 40)

Stb_Truetype_Glyph :: struct {
	width:             i64,
	height:            i64,
	x_offset:          i64,
	y_offset:          i64,
	advance_width:     i64,
	left_side_bearing: i64,
	glyph_index:       i64,
}
#assert(size_of(Stb_Truetype_Glyph) == 56)

// The faults of the module in the field found: Stb_Truetype_Fault of
// stb_truetype_entry.c.
Stb_Truetype_Fault :: enum i64 {
	Font_Too_Short    = 1,
	Tag_Unknown       = 2,
	Directory_Outside = 3,
	Table_Outside     = 4,
	Hhea_Damaged      = 7,
	Glyph_Damaged     = 14,
}

// Plan value: the largest pixel height of the module.
STB_TRUETYPE_TEST_PIXEL_HEIGHT_LIMIT :: 1024
// Plan value: the arena and the bitmap of a glyph of 64 pixels, with room.
STB_TRUETYPE_TEST_ARENA_BYTES :: 1 << 20
STB_TRUETYPE_TEST_BITMAP_BYTES :: 1 << 20

Stb_Truetype_Exports :: struct {
	read_metrics: proc "c" (font: ^module.Table_Place, metrics: ^module.Table_Place, error: ^errors.Error_Record) -> Answer,
	rasterize:    proc "c" (font: ^module.Table_Place, codepoint: i64, pixel_height: i64, bitmap: ^module.Table_Place, glyph: ^module.Table_Place, arena: ^module.Table_Place, error: ^errors.Error_Record) -> Answer,
}

stb_truetype_exports :: proc(loaded: Loaded_Module) -> Stb_Truetype_Exports {
	return {
		read_metrics = auto_cast export_of(loaded, "stb_truetype_read_metrics"),
		rasterize = auto_cast export_of(loaded, "stb_truetype_rasterize"),
	}
}

stb_truetype_test_font :: proc(t: ^testing.T) -> (font: []u8, ok: bool) {
	path := os.get_env("LEXPKGS_TEST_FONT", context.temp_allocator)
	if !testing.expect(t, path != "", "the environment names no LEXPKGS_TEST_FONT: enter the shell of the flake") {
		return
	}
	data, error := os.read_entire_file(path, context.temp_allocator)
	if !testing.expectf(t, error == nil, "cannot read %s", path) {
		return
	}
	return data, true
}

stb_truetype_test_u16 :: proc(bytes: []u8, at: int) -> int {
	return int(bytes[at]) << 8 | int(bytes[at + 1])
}

stb_truetype_test_i16 :: proc(bytes: []u8, at: int) -> int {
	return int(i16(u16(stb_truetype_test_u16(bytes, at))))
}

stb_truetype_test_u32 :: proc(bytes: []u8, at: int) -> int {
	return stb_truetype_test_u16(bytes, at) << 16 | stb_truetype_test_u16(bytes, at + 2)
}

stb_truetype_test_put_u16 :: proc(bytes: []u8, at: int, value: int) {
	bytes[at] = u8(value >> 8)
	bytes[at + 1] = u8(value)
}

stb_truetype_test_put_u32 :: proc(bytes: []u8, at: int, value: int) {
	stb_truetype_test_put_u16(bytes, at, value >> 16)
	stb_truetype_test_put_u16(bytes, at + 2, value)
}

// The offset of a table and of its entry in the directory, or -1.
stb_truetype_test_table :: proc(font: []u8, tag: string) -> (offset: int, entry: int) {
	count := stb_truetype_test_u16(font, 4)
	for index in 0 ..< count {
		entry = 12 + 16 * index
		if string(font[entry:entry + 4]) == tag {
			return stb_truetype_test_u32(font, entry + 8), entry
		}
	}
	return -1, -1
}

// The advance width and the left side bearing of a glyph, from hmtx.
stb_truetype_test_horizontal_metrics :: proc(font: []u8, glyph: int) -> (advance: int, bearing: int) {
	hhea, _ := stb_truetype_test_table(font, "hhea")
	hmtx, _ := stb_truetype_test_table(font, "hmtx")
	long_count := stb_truetype_test_u16(font, hhea + 34)
	if glyph < long_count {
		return stb_truetype_test_u16(font, hmtx + 4 * glyph), stb_truetype_test_i16(font, hmtx + 4 * glyph + 2)
	}
	return stb_truetype_test_u16(font, hmtx + 4 * (long_count - 1)), stb_truetype_test_i16(font, hmtx + 4 * long_count + 2 * (glyph - long_count))
}

// The offset in the font of the loca entry of a glyph, and the box of the
// glyph header in glyf.
stb_truetype_test_glyph_box :: proc(font: []u8, glyph: int) -> (loca_entry: int, long_offsets: bool, x_min: int, y_min: int, x_max: int, y_max: int) {
	head, _ := stb_truetype_test_table(font, "head")
	loca, _ := stb_truetype_test_table(font, "loca")
	glyf, _ := stb_truetype_test_table(font, "glyf")
	long_offsets = stb_truetype_test_u16(font, head + 50) == 1
	start: int
	if long_offsets {
		loca_entry = loca + 4 * glyph
		start = stb_truetype_test_u32(font, loca_entry)
	} else {
		loca_entry = loca + 2 * glyph
		start = 2 * stb_truetype_test_u16(font, loca_entry)
	}
	at := glyf + start
	return loca_entry, long_offsets, stb_truetype_test_i16(font, at + 2), stb_truetype_test_i16(font, at + 4), stb_truetype_test_i16(font, at + 6), stb_truetype_test_i16(font, at + 8)
}

Stb_Truetype_Drawn :: struct {
	answer: Answer,
	error:  errors.Error_Record,
	glyph:  Stb_Truetype_Glyph,
	bitmap: []u8,
	rows:   u64,
}

stb_truetype_draw :: proc(exports: Stb_Truetype_Exports, font: []u8, codepoint: i64, pixel_height: i64, bitmap_bytes: int, glyph_rows: int, arena: []u8) -> (drawn: Stb_Truetype_Drawn) {
	bitmap := make([]u8, bitmap_bytes, context.temp_allocator)
	glyphs: [1]Stb_Truetype_Glyph
	font_place := place_read(font)
	bitmap_place := place_append(bitmap)
	glyph_place := place_of_records(glyphs[:glyph_rows])
	arena_place := place_read(arena)
	drawn.answer = exports.rasterize(&font_place, codepoint, pixel_height, &bitmap_place, &glyph_place, &arena_place, &drawn.error)
	drawn.bitmap = bitmap[:bitmap_place.count]
	drawn.rows = glyph_place.count
	drawn.glyph = glyphs[0]
	return
}

stb_truetype_ink :: proc(bitmap: []u8) -> (inked: int, full: int) {
	for value in bitmap {
		inked += int(value != 0)
		full += int(value == 255)
	}
	return
}

@(test)
stb_truetype_builds_freestanding :: proc(t: ^testing.T) {
	expect_freestanding(t, .Stb_Truetype)
}

@(test)
stb_truetype_refuses_bad_arguments :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Stb_Truetype)
	if !ok {
		return
	}
	defer package_unload(loaded)
	font, font_ok := stb_truetype_test_font(t)
	if !font_ok {
		return
	}
	exports := stb_truetype_exports(loaded)
	read_metrics := export_number(loaded, "stb_truetype_read_metrics")
	rasterize := export_number(loaded, "stb_truetype_rasterize")
	arena := make([]u8, STB_TRUETYPE_TEST_ARENA_BYTES)
	defer delete(arena)

	metrics_of :: proc(exports: Stb_Truetype_Exports, font: []u8) -> (answer: Answer, error: errors.Error_Record, rows: u64) {
		metrics: [1]Stb_Truetype_Metrics
		font_place := place_read(font)
		metrics_place := place_of_records(metrics[:])
		answer = exports.read_metrics(&font_place, &metrics_place, &error)
		return answer, error, metrics_place.count
	}

	// An empty font.
	answer, error, rows := metrics_of(exports, font[:0])
	expect_refusal(t, answer, error, .Argument_Refused, .Empty, 1, read_metrics)
	drawn := stb_truetype_draw(exports, font[:0], 'M', 32, 4096, 1, arena)
	expect_refusal(t, drawn.answer, drawn.error, .Argument_Refused, .Empty, 1, rasterize)

	// Bytes that are not a font, and bytes too short for the offset table.
	text := transmute([]u8)string("this text is no font, but it has more than twelve bytes")
	answer, error, rows = metrics_of(exports, text)
	expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 1, read_metrics)
	testing.expect_value(t, error.found, i64(Stb_Truetype_Fault.Tag_Unknown))
	answer, error, rows = metrics_of(exports, font[:8])
	expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 1, read_metrics)
	testing.expect_value(t, error.found, i64(Stb_Truetype_Fault.Font_Too_Short))
	testing.expect_value(t, rows, 0)

	// A cut font: the directory is whole, its tables are not.
	answer, error, rows = metrics_of(exports, font[:4096])
	expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 1, read_metrics)
	testing.expect_value(t, error.found, i64(Stb_Truetype_Fault.Table_Outside))
	drawn = stb_truetype_draw(exports, font[:4096], 'M', 32, 4096, 1, arena)
	expect_refusal(t, drawn.answer, drawn.error, .Data_Damaged, .Damaged, 1, rasterize)

	// A table directory that points outside the bytes: a table whose end
	// passes the end of the font, and more entries than the font holds.
	changed := make([]u8, len(font), context.temp_allocator)
	copy(changed, font)
	_, cmap_entry := stb_truetype_test_table(changed, "cmap")
	stb_truetype_test_put_u32(changed, cmap_entry + 8, len(font) - 2)
	answer, error, rows = metrics_of(exports, changed)
	expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 1, read_metrics)
	testing.expect_value(t, error.found, i64(Stb_Truetype_Fault.Table_Outside))
	copy(changed, font)
	stb_truetype_test_put_u16(changed, 4, 0xffff)
	answer, error, rows = metrics_of(exports, changed)
	expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 1, read_metrics)
	testing.expect_value(t, error.found, i64(Stb_Truetype_Fault.Directory_Outside))

	// No long horizontal metric: stb_truetype reads hmtx before its start.
	copy(changed, font)
	hhea, _ := stb_truetype_test_table(changed, "hhea")
	stb_truetype_test_put_u16(changed, hhea + 34, 0)
	answer, error, rows = metrics_of(exports, changed)
	expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 1, read_metrics)
	testing.expect_value(t, error.found, i64(Stb_Truetype_Fault.Hhea_Damaged))

	// A glyph whose loca range passes the end of glyf.
	sound := stb_truetype_draw(exports, font, 'M', 32, 4096, 1, arena)
	if testing.expect_value(t, sound.answer.outcome, .Succeeded) {
		copy(changed, font)
		next_entry, long_offsets, _, _, _, _ := stb_truetype_test_glyph_box(changed, int(sound.glyph.glyph_index) + 1)
		if long_offsets {
			stb_truetype_test_put_u32(changed, next_entry, 0x7fff_fff0)
		} else {
			stb_truetype_test_put_u16(changed, next_entry, 0xfff0)
		}
		drawn = stb_truetype_draw(exports, changed, 'M', 32, 4096, 1, arena)
		expect_refusal(t, drawn.answer, drawn.error, .Data_Damaged, .Damaged, 1, rasterize)
		testing.expect_value(t, drawn.error.found, i64(Stb_Truetype_Fault.Glyph_Damaged))
	}

	// A codepoint out of Unicode, and a codepoint that the font lacks.
	drawn = stb_truetype_draw(exports, font, -1, 32, 4096, 1, arena)
	expect_refusal(t, drawn.answer, drawn.error, .Argument_Refused, .Out_Of_Range, 2, rasterize)
	drawn = stb_truetype_draw(exports, font, 0x110000, 32, 4096, 1, arena)
	expect_refusal(t, drawn.answer, drawn.error, .Argument_Refused, .Out_Of_Range, 2, rasterize)
	testing.expect_value(t, drawn.error.limit, 0x10ffff)
	drawn = stb_truetype_draw(exports, font, 0x10fffd, 32, 4096, 1, arena)
	expect_refusal(t, drawn.answer, drawn.error, .Nothing_Has_That_Name, .Absent, 2, rasterize)
	testing.expect_value(t, drawn.error.value, 0x10fffd)
	testing.expect_value(t, drawn.rows, 0)

	// A pixel height of 0 and past the limit.
	drawn = stb_truetype_draw(exports, font, 'M', 0, 4096, 1, arena)
	expect_refusal(t, drawn.answer, drawn.error, .Argument_Refused, .Out_Of_Range, 3, rasterize)
	testing.expect_value(t, drawn.error.value, 0)
	drawn = stb_truetype_draw(exports, font, 'M', STB_TRUETYPE_TEST_PIXEL_HEIGHT_LIMIT + 1, 4096, 1, arena)
	expect_refusal(t, drawn.answer, drawn.error, .Argument_Refused, .Out_Of_Range, 3, rasterize)
	testing.expect_value(t, drawn.error.value, STB_TRUETYPE_TEST_PIXEL_HEIGHT_LIMIT + 1)
	testing.expect_value(t, drawn.error.limit, STB_TRUETYPE_TEST_PIXEL_HEIGHT_LIMIT)

	// An output too small: nothing is written, and the record names the
	// bytes of the bitmap.
	drawn = stb_truetype_draw(exports, font, 'M', 32, 10, 1, arena)
	expect_refusal(t, drawn.answer, drawn.error, .Budget_Or_Capacity_Exhausted, .Too_Small, 4, rasterize)
	testing.expect_value(t, drawn.error.value, 10)
	testing.expect_value(t, drawn.error.limit, sound.glyph.width * sound.glyph.height)
	testing.expect_value(t, len(drawn.bitmap), 0)
	testing.expect_value(t, drawn.rows, 0)
	drawn = stb_truetype_draw(exports, font, 'M', 32, 4096, 0, arena)
	expect_refusal(t, drawn.answer, drawn.error, .Budget_Or_Capacity_Exhausted, .Too_Small, 5, rasterize)
	{
		font_place := place_read(font)
		no_rows := place_of_records([]Stb_Truetype_Metrics{})
		answer = exports.read_metrics(&font_place, &no_rows, &error)
		expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Too_Small, 2, read_metrics)
	}

	// An arena of no byte, and an arena too small for the rasterizer.
	drawn = stb_truetype_draw(exports, font, 'M', 32, 4096, 1, arena[:0])
	expect_refusal(t, drawn.answer, drawn.error, .Budget_Or_Capacity_Exhausted, .Full, 6, rasterize)
	drawn = stb_truetype_draw(exports, font, 'M', 32, 4096, 1, arena[:4096])
	expect_refusal(t, drawn.answer, drawn.error, .Budget_Or_Capacity_Exhausted, .Full, 6, rasterize)
	testing.expect_value(t, drawn.error.value, 4096)
	testing.expect_value(t, len(drawn.bitmap), 0)
	testing.expect_value(t, drawn.rows, 0)

	// A place with no address and a capacity names no memory.
	{
		font_place := place_read(font)
		no_memory := module.Table_Place{0, 0, 16}
		glyphs: [1]Stb_Truetype_Glyph
		glyph_place := place_of_records(glyphs[:])
		arena_place := place_read(arena)
		answer = exports.rasterize(&font_place, 'M', 32, &no_memory, &glyph_place, &arena_place, &error)
		expect_refusal(t, answer, error, .Argument_Refused, .Bad_Address, 4, rasterize)
	}
}

@(test)
stb_truetype_reads_dejavu_sans :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Stb_Truetype)
	if !ok {
		return
	}
	defer package_unload(loaded)
	font, font_ok := stb_truetype_test_font(t)
	if !font_ok {
		return
	}
	exports := stb_truetype_exports(loaded)
	arena := make([]u8, STB_TRUETYPE_TEST_ARENA_BYTES)
	defer delete(arena)

	// The metrics equal the tables that the test reads itself.
	metrics: [1]Stb_Truetype_Metrics
	font_place := place_read(font)
	metrics_place := place_of_records(metrics[:])
	error: errors.Error_Record
	answer := exports.read_metrics(&font_place, &metrics_place, &error)
	if !testing.expectf(t, answer.outcome == .Succeeded && answer.value == 1, "read_metrics gives %v %v", answer, error) {
		return
	}
	testing.expect_value(t, metrics_place.count, 1)
	head, _ := stb_truetype_test_table(font, "head")
	hhea, _ := stb_truetype_test_table(font, "hhea")
	maxp, _ := stb_truetype_test_table(font, "maxp")
	units_per_em := stb_truetype_test_u16(font, head + 18)
	ascent := stb_truetype_test_i16(font, hhea + 4)
	descent := stb_truetype_test_i16(font, hhea + 6)
	glyph_count := stb_truetype_test_u16(font, maxp + 4)
	testing.expect_value(t, metrics[0].units_per_em, i64(units_per_em))
	testing.expect_value(t, metrics[0].ascent, i64(ascent))
	testing.expect_value(t, metrics[0].descent, i64(descent))
	testing.expect_value(t, metrics[0].line_gap, i64(stb_truetype_test_i16(font, hhea + 8)))
	testing.expect_value(t, metrics[0].glyph_count, i64(glyph_count))
	testing.expect(t, units_per_em == 2048 && glyph_count > 1000, "DejaVu Sans has 2048 units per em and more than 1000 glyphs")

	// Each glyph: the metrics of hmtx, and the box of the glyph header at the
	// scale of the pixel height.
	PIXEL_HEIGHT :: 64
	scale := f64(PIXEL_HEIGHT) / f64(ascent - descent)
	codepoints := [?]rune{'M', '.', 'A', 'g', 0x00e9, 0x20ac, ' '}
	drawn_m, drawn_dot: Stb_Truetype_Drawn
	for codepoint in codepoints {
		drawn := stb_truetype_draw(exports, font, i64(codepoint), PIXEL_HEIGHT, STB_TRUETYPE_TEST_BITMAP_BYTES, 1, arena)
		if !testing.expectf(t, drawn.answer.outcome == .Succeeded, "U+%04X gives %v %v", codepoint, drawn.answer, drawn.error) {
			continue
		}
		glyph := drawn.glyph
		testing.expect_value(t, drawn.rows, 1)
		testing.expect_value(t, drawn.answer.value, glyph.width * glyph.height)
		testing.expect_value(t, i64(len(drawn.bitmap)), glyph.width * glyph.height)
		testing.expectf(t, glyph.glyph_index > 0 && glyph.glyph_index < i64(glyph_count), "U+%04X: glyph %d", codepoint, glyph.glyph_index)
		advance, bearing := stb_truetype_test_horizontal_metrics(font, int(glyph.glyph_index))
		testing.expectf(t, glyph.advance_width == i64(advance) && glyph.left_side_bearing == i64(bearing), "U+%04X: hmtx gives %d %d, the module %d %d", codepoint, advance, bearing, glyph.advance_width, glyph.left_side_bearing)
		if codepoint == ' ' {
			testing.expect(t, glyph.width == 0 && glyph.height == 0, "the space has no bitmap")
			continue
		}
		_, _, x_min, y_min, x_max, y_max := stb_truetype_test_glyph_box(font, int(glyph.glyph_index))
		expected_width := i64(int(f64(x_max) * scale + 0.999999) - int(f64(x_min) * scale - (0.999999 if x_min < 0 else 0)))
		expected_height := i64(f64(y_max - y_min) * scale)
		testing.expectf(t, abs(glyph.width - expected_width) <= 2 && abs(glyph.height - expected_height) <= 2, "U+%04X: box %dx%d, the glyph header gives about %dx%d", codepoint, glyph.width, glyph.height, expected_width, expected_height)
		testing.expectf(t, abs(glyph.y_offset + i64(f64(y_max) * scale)) <= 1, "U+%04X: the top row %d, the glyph header gives %d", codepoint, glyph.y_offset, -i64(f64(y_max) * scale))
		inked, full := stb_truetype_ink(drawn.bitmap)
		testing.expectf(t, inked > 0 && full > 0, "U+%04X has ink: %d pixels, %d full", codepoint, inked, full)
		if codepoint == 'M' {
			drawn_m = drawn
		} else if codepoint == '.' {
			drawn_dot = drawn
		}
	}

	// The 'M' stands on the baseline with the cap height: the OS/2 table of
	// DejaVu Sans has version 1, with no sCapHeight, so the cap height is the
	// top of the outline of 'M' in its glyph header. The '.' is smaller.
	_, _, _, m_bottom, _, m_top := stb_truetype_test_glyph_box(font, int(drawn_m.glyph.glyph_index))
	cap_height := f64(m_top) * scale
	testing.expect_value(t, m_bottom, 0)
	testing.expectf(t, abs(f64(drawn_m.glyph.height) - cap_height) <= 1, "the M is %d pixels high, the cap height is %f pixels", drawn_m.glyph.height, cap_height)
	testing.expectf(t, drawn_m.glyph.height > PIXEL_HEIGHT / 2 && drawn_m.glyph.height < PIXEL_HEIGHT, "the M is %d pixels high", drawn_m.glyph.height)
	testing.expectf(t, drawn_m.glyph.y_offset + drawn_m.glyph.height >= 0 && drawn_m.glyph.y_offset + drawn_m.glyph.height <= 1, "the M ends on the baseline: %d + %d", drawn_m.glyph.y_offset, drawn_m.glyph.height)
	m_ink, _ := stb_truetype_ink(drawn_m.bitmap)
	dot_ink, _ := stb_truetype_ink(drawn_dot.bitmap)
	testing.expect(t, drawn_dot.glyph.width < drawn_m.glyph.width && drawn_dot.glyph.height < drawn_m.glyph.height, "the . is smaller than the M")
	testing.expect(t, dot_ink < m_ink, "the . has less ink than the M")

	// The same glyph at another call gives the same bitmap: the call keeps
	// no state.
	again := stb_truetype_draw(exports, font, 'M', PIXEL_HEIGHT, STB_TRUETYPE_TEST_BITMAP_BYTES, 1, arena)
	testing.expect(t, again.answer.outcome == .Succeeded && string(again.bitmap) == string(drawn_m.bitmap), "a second draw of M gives the same bitmap")
}
