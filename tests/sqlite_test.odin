#+build !freestanding
// The test of the module of SQLite: the refusals and the edges first, then
// typed queries, 10000 rows, VACUUM, the dirty ranges, a reopen over the
// synced bytes only, and the limits of the heap and of the database place.
package lexpkgs_tests

import "core:fmt"
import "core:slice"
import "core:strings"
import "core:testing"
import "modus:contract/call_outcome"
import "modus:contract/errors"
import module "modus:contract/module"

// The result codes of SQLite that the test reads: the values of sqlite3.h.
Sqlite_Result_Code :: enum i64 {
	Error    = 1,
	Readonly = 8,
	Full     = 13,
	Not_A_Db = 26,
}

Sqlite_Value_Kind :: enum u8 {
	None      = 0,
	Null      = 1,
	Integer   = 2,
	Real_Bits = 3,
	Text      = 4,
	Blob      = 5,
}

Sqlite_Open_Options :: struct {
	fresh:          u8,
	read_only:      u8,
	reserved:       [2]u8,
	page_size:      u32,
	random_seed:    u64,
	database_bytes: u64,
	heap_bytes:     u32,
	reserved_2:     u32,
}
#assert(size_of(Sqlite_Open_Options) == 32)

Sqlite_Session_Info :: struct {
	version_number: i64,
	database_bytes: u64,
	dirty_pages:    u64,
	page_size:      u32,
	open:           u8,
	read_only:      u8,
	reserved:       [2]u8,
}
#assert(size_of(Sqlite_Session_Info) == 32)

Sqlite_Column_Row :: struct {
	column_index:   u32,
	declared_kind:  Sqlite_Value_Kind,
	name_length:    u8,
	name_truncated: u8,
	reserved:       u8,
	name:           [64]u8,
}
#assert(size_of(Sqlite_Column_Row) == 72)

Sqlite_Cell_Row :: struct {
	row_index:       u32,
	column_index:    u32,
	value_kind:      Sqlite_Value_Kind,
	reserved:        [7]u8,
	integer_or_bits: i64,
	payload_offset:  u32,
	payload_length:  u32,
}
#assert(size_of(Sqlite_Cell_Row) == 32)

Sqlite_Query_Summary :: struct {
	column_count:   u32,
	row_count:      u32,
	changes:        i64,
	dirty_pages:    u64,
	database_bytes: u64,
	has_rows:       u8,
	reserved:       [7]u8,
}
#assert(size_of(Sqlite_Query_Summary) == 40)

Sqlite_Dirty_Range_Row :: struct {
	byte_offset: u64,
	byte_length: u64,
}
#assert(size_of(Sqlite_Dirty_Range_Row) == 16)

Sqlite_Exports :: struct {
	session_open:            proc "c" (options: ^Sqlite_Open_Options, database: ^module.Table_Place, info: ^module.Table_Place, error: ^errors.Error_Record) -> Answer,
	session_execute:         proc "c" (sql: ^Text, database: ^module.Table_Place, columns: ^module.Table_Place, cells: ^module.Table_Place, payload: ^module.Table_Place, diagnostic: ^module.Table_Place, summary: ^module.Table_Place, error: ^errors.Error_Record) -> Answer,
	session_dirty_ranges:    proc "c" (ranges: ^module.Table_Place, error: ^errors.Error_Record) -> Answer,
	session_mark_synced:     proc "c" (error: ^errors.Error_Record) -> Answer,
	session_info:            proc "c" (info: ^module.Table_Place, error: ^errors.Error_Record) -> Answer,
	session_last_diagnostic: proc "c" (diagnostic: ^module.Table_Place, error: ^errors.Error_Record) -> Answer,
	session_close:           proc "c" (database: ^module.Table_Place, error: ^errors.Error_Record) -> Answer,
	version_number:          proc "c" () -> i64,
}

// The exports in the order of sqlite.manifest: the number of each is the
// operation of its error record.
SQLITE_EXPORT_NAMES := [?]string {
	"sqlite_session_open",
	"sqlite_session_execute",
	"sqlite_session_dirty_ranges",
	"sqlite_session_mark_synced",
	"sqlite_session_info",
	"sqlite_session_last_diagnostic",
	"sqlite_session_close",
	"sqlite_version_number",
}

SQLITE_OPERATION_OPEN :: 1
SQLITE_OPERATION_EXECUTE :: 2
SQLITE_OPERATION_DIRTY_RANGES :: 3
SQLITE_OPERATION_INFO :: 5
SQLITE_OPERATION_LAST_DIAGNOSTIC :: 6
SQLITE_OPERATION_CLOSE :: 7

sqlite_exports :: proc(loaded: Loaded_Module) -> Sqlite_Exports {
	return {
		session_open = auto_cast export_of(loaded, "sqlite_session_open"),
		session_execute = auto_cast export_of(loaded, "sqlite_session_execute"),
		session_dirty_ranges = auto_cast export_of(loaded, "sqlite_session_dirty_ranges"),
		session_mark_synced = auto_cast export_of(loaded, "sqlite_session_mark_synced"),
		session_info = auto_cast export_of(loaded, "sqlite_session_info"),
		session_last_diagnostic = auto_cast export_of(loaded, "sqlite_session_last_diagnostic"),
		session_close = auto_cast export_of(loaded, "sqlite_session_close"),
		version_number = auto_cast export_of(loaded, "sqlite_version_number"),
	}
}

// The places of the answer of one query.
Sqlite_Buffers :: struct {
	columns:    []Sqlite_Column_Row,
	cells:      []Sqlite_Cell_Row,
	payload:    []u8,
	diagnostic: []u8,
}

// Plan values: the places of the answers of the queries of the test.
sqlite_buffers_make :: proc() -> Sqlite_Buffers {
	return {make([]Sqlite_Column_Row, 72), make([]Sqlite_Cell_Row, 16384), make([]u8, 256 << 10), make([]u8, 512)}
}

sqlite_buffers_delete :: proc(buffers: Sqlite_Buffers) {
	delete(buffers.columns)
	delete(buffers.cells)
	delete(buffers.payload)
	delete(buffers.diagnostic)
}

Sqlite_Result :: struct {
	answer:        Answer,
	error:         errors.Error_Record,
	summary:       Sqlite_Query_Summary,
	summary_count: u64,
	columns:       []Sqlite_Column_Row,
	cells:         []Sqlite_Cell_Row,
	payload:       []u8,
	diagnostic:    string,
}

sqlite_open :: proc(exports: Sqlite_Exports, options: Sqlite_Open_Options, database: []u8) -> (answer: Answer, info: Sqlite_Session_Info, error: errors.Error_Record) {
	options := options
	database_place := place_read(database)
	rows: [1]Sqlite_Session_Info
	info_place := place_of_records(rows[:])
	answer = exports.session_open(&options, &database_place, &info_place, &error)
	if info_place.count == 1 {
		info = rows[0]
	}
	return
}

sqlite_execute :: proc(exports: Sqlite_Exports, sql: string, database: []u8, buffers: Sqlite_Buffers) -> (result: Sqlite_Result) {
	text := text_of(sql)
	database_place := place_read(database)
	columns_place := place_of_records(buffers.columns)
	cells_place := place_of_records(buffers.cells)
	payload_place := place_append(buffers.payload)
	diagnostic_place := place_append(buffers.diagnostic)
	summary: [1]Sqlite_Query_Summary
	summary_place := place_of_records(summary[:])
	result.answer = exports.session_execute(&text, &database_place, &columns_place, &cells_place, &payload_place, &diagnostic_place, &summary_place, &result.error)
	result.summary = summary[0]
	result.summary_count = summary_place.count
	result.columns = buffers.columns[:min(int(columns_place.count), len(buffers.columns))]
	result.cells = buffers.cells[:min(int(cells_place.count), len(buffers.cells))]
	result.payload = buffers.payload[:min(int(payload_place.count), len(buffers.payload))]
	result.diagnostic = string(buffers.diagnostic[:min(int(diagnostic_place.count), len(buffers.diagnostic))])
	return
}

sqlite_close :: proc(exports: Sqlite_Exports, database: []u8) -> (answer: Answer, error: errors.Error_Record) {
	database_place := place_read(database)
	answer = exports.session_close(&database_place, &error)
	return
}

sqlite_info :: proc(exports: Sqlite_Exports) -> (answer: Answer, info: Sqlite_Session_Info) {
	error: errors.Error_Record
	rows: [1]Sqlite_Session_Info
	place := place_of_records(rows[:])
	answer = exports.session_info(&place, &error)
	info = rows[0]
	return
}

sqlite_cell_text :: proc(cell: Sqlite_Cell_Row, payload: []u8) -> string {
	return string(payload[cell.payload_offset:][:cell.payload_length])
}

sqlite_cell_real :: proc(cell: Sqlite_Cell_Row) -> f64 {
	return transmute(f64)cell.integer_or_bits
}

sqlite_expect_success :: proc(t: ^testing.T, result: Sqlite_Result, location := #caller_location) -> bool {
	return testing.expectf(t, result.answer.outcome == .Succeeded, "the outcome is %v (kind %v, argument %d, found %d): %s", result.answer.outcome, errors.Kind(result.error.kind), result.error.argument, result.error.found, result.diagnostic, loc = location)
}

// Copies the dirty ranges into store, as a commit to the copy-on-write store
// of modus does, and marks them synced. The first call lends room for one
// range: more ranges give the refusal that names their count.
sqlite_sync :: proc(t: ^testing.T, exports: Sqlite_Exports, database: []u8, store: ^[dynamic]u8, database_bytes: u64) {
	error: errors.Error_Record
	one: [1]Sqlite_Dirty_Range_Row
	place := place_of_records(one[:])
	answer := exports.session_dirty_ranges(&place, &error)
	ranges: []Sqlite_Dirty_Range_Row
	if answer.outcome == .Succeeded {
		ranges = one[:int(place.count)]
	} else {
		expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Too_Small, 1, SQLITE_OPERATION_DIRTY_RANGES)
		testing.expect_value(t, place.count, 0)
		testing.expect_value(t, error.value, 1)
		needed := error.limit
		all := make([]Sqlite_Dirty_Range_Row, needed, context.temp_allocator)
		place = place_of_records(all)
		answer = exports.session_dirty_ranges(&place, &error)
		testing.expect_value(t, answer.outcome, call_outcome.Call_Outcome.Succeeded)
		testing.expect_value(t, answer.value, needed)
		ranges = all[:int(place.count)]
	}
	for dirty in ranges {
		testing.expect(t, dirty.byte_length > 0, "a dirty range has bytes")
		testing.expectf(t, dirty.byte_offset <= database_bytes && dirty.byte_length <= database_bytes - dirty.byte_offset, "the dirty range %v ends inside the %d bytes of the database", dirty, database_bytes)
	}
	if u64(len(store)) < database_bytes {
		resize(store, int(database_bytes))
	}
	for dirty in ranges {
		copy(store[dirty.byte_offset:][:dirty.byte_length], database[dirty.byte_offset:][:dirty.byte_length])
	}
	// The size of the store follows the database, as after a shrink.
	resize(store, int(database_bytes))
	marked := exports.session_mark_synced(&error)
	testing.expect_value(t, marked.outcome, call_outcome.Call_Outcome.Succeeded)
	_, info := sqlite_info(exports)
	testing.expect_value(t, info.dirty_pages, 0)
}

sqlite_expect_integrity :: proc(t: ^testing.T, exports: Sqlite_Exports, database: []u8, buffers: Sqlite_Buffers, location := #caller_location) {
	check := sqlite_execute(exports, "PRAGMA integrity_check;", database, buffers)
	if sqlite_expect_success(t, check, location) && testing.expect_value(t, len(check.cells), 1, location) {
		testing.expect_value(t, sqlite_cell_text(check.cells[0], check.payload), "ok", location)
	}
}

@(test)
sqlite_builds_freestanding :: proc(t: ^testing.T) {
	expect_freestanding(t, .Sqlite)
}

@(test)
sqlite_numbers_its_exports_in_the_manifest_order :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Sqlite)
	if !ok {
		return
	}
	defer package_unload(loaded)
	for name, index in SQLITE_EXPORT_NAMES {
		testing.expectf(t, export_number(loaded, name) == i64(index + 1), "%s has the number %d", name, export_number(loaded, name))
	}
	exports := sqlite_exports(loaded)
	testing.expect_value(t, exports.version_number(), 3054001)
	// The data that SQLite changes once at load time stays read only after it.
	read_only_after_load := false
	for index in 1 ..< module.count(loaded.file, .Segments) {
		segment, _ := module.record(loaded.file, .Segments, index, module.Segment)
		read_only_after_load ||= .Read_Only_After_Load in segment.flags
	}
	testing.expect(t, read_only_after_load, "the module has a Read_Only_After_Load segment")
}

@(test)
sqlite_refuses_calls_on_a_closed_session :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Sqlite)
	if !ok {
		return
	}
	defer package_unload(loaded)
	exports := sqlite_exports(loaded)
	database := make([]u8, 64 << 10)
	defer delete(database)
	buffers := sqlite_buffers_make()
	defer sqlite_buffers_delete(buffers)

	answer, info := sqlite_info(exports)
	testing.expect_value(t, answer.outcome, call_outcome.Call_Outcome.Succeeded)
	testing.expect_value(t, answer.value, 0)
	testing.expect_value(t, info.open, 0)
	testing.expect_value(t, info.version_number, 3054001)

	result := sqlite_execute(exports, "SELECT 1;", database, buffers)
	expect_refusal(t, result.answer, result.error, .Wrong_State, .State, 0, SQLITE_OPERATION_EXECUTE)
	error: errors.Error_Record
	ranges: [8]Sqlite_Dirty_Range_Row
	ranges_place := place_of_records(ranges[:])
	expect_refusal(t, exports.session_dirty_ranges(&ranges_place, &error), error, .Wrong_State, .State, 0, SQLITE_OPERATION_DIRTY_RANGES)
	expect_refusal(t, exports.session_mark_synced(&error), error, .Wrong_State, .State, 0, 4)
	closed, close_error := sqlite_close(exports, database)
	expect_refusal(t, closed, close_error, .Wrong_State, .State, 0, SQLITE_OPERATION_CLOSE)
}

@(test)
sqlite_refuses_bad_open_options :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Sqlite)
	if !ok {
		return
	}
	defer package_unload(loaded)
	exports := sqlite_exports(loaded)
	database := make([]u8, 64 << 10)
	defer delete(database)

	answer, _, error := sqlite_open(exports, {fresh = 2}, database)
	expect_refusal(t, answer, error, .Argument_Refused, .Bad_Value, 1, SQLITE_OPERATION_OPEN)
	testing.expect_value(t, error.value, 2)
	answer, _, error = sqlite_open(exports, {read_only = 3}, database)
	expect_refusal(t, answer, error, .Argument_Refused, .Bad_Value, 1, SQLITE_OPERATION_OPEN)
	answer, _, error = sqlite_open(exports, {fresh = 1, read_only = 1}, database)
	expect_refusal(t, answer, error, .Argument_Refused, .Bad_Value, 1, SQLITE_OPERATION_OPEN)
	answer, _, error = sqlite_open(exports, {fresh = 1, page_size = 1024}, database)
	expect_refusal(t, answer, error, .Argument_Refused, .Not_Multiple, 1, SQLITE_OPERATION_OPEN)
	testing.expect_value(t, error.limit, 4096)
	answer, _, error = sqlite_open(exports, {fresh = 1, page_size = 8192}, database)
	expect_refusal(t, answer, error, .Argument_Refused, .Out_Of_Range, 1, SQLITE_OPERATION_OPEN)
	answer, _, error = sqlite_open(exports, {fresh = 1, heap_bytes = 1024}, database)
	expect_refusal(t, answer, error, .Argument_Refused, .Too_Small, 1, SQLITE_OPERATION_OPEN)
	testing.expect_value(t, error.limit, 64 << 10)
	answer, _, error = sqlite_open(exports, {fresh = 1, heap_bytes = 8 << 20}, database)
	expect_refusal(t, answer, error, .Argument_Refused, .Too_Long, 1, SQLITE_OPERATION_OPEN)
	testing.expect_value(t, error.limit, 4 << 20)
	answer, _, error = sqlite_open(exports, {fresh = 1}, database[:1024])
	expect_refusal(t, answer, error, .Argument_Refused, .Too_Small, 2, SQLITE_OPERATION_OPEN)
	testing.expect_value(t, error.value, 1024)
	testing.expect_value(t, error.limit, 4096)
	answer, _, error = sqlite_open(exports, {fresh = 1, database_bytes = 4096}, database)
	expect_refusal(t, answer, error, .Argument_Refused, .Bad_Value, 1, SQLITE_OPERATION_OPEN)
	answer, _, error = sqlite_open(exports, {database_bytes = 128 << 10}, database)
	expect_refusal(t, answer, error, .Argument_Refused, .Out_Of_Range, 1, SQLITE_OPERATION_OPEN)
	testing.expect_value(t, error.limit, 64 << 10)

	// An info table with no room: the open does nothing.
	options := Sqlite_Open_Options{fresh = 1}
	database_place := place_read(database)
	no_info := place_of_records([]Sqlite_Session_Info{})
	answer = exports.session_open(&options, &database_place, &no_info, &error)
	expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Too_Small, 3, SQLITE_OPERATION_OPEN)
	testing.expect_value(t, error.limit, 1)
	_, info := sqlite_info(exports)
	testing.expect_value(t, info.open, 0)

	// Damaged database bytes are refused at the open.
	damaged := make([]u8, 8192)
	defer delete(damaged)
	for &value, index in damaged {
		value = u8((index * 37 + 13) & 0xFF)
	}
	answer, _, error = sqlite_open(exports, {database_bytes = 8192}, damaged)
	expect_refusal(t, answer, error, .Data_Damaged, .Damaged, 2, SQLITE_OPERATION_OPEN)
	testing.expect_value(t, error.found, i64(Sqlite_Result_Code.Not_A_Db))
	_, info = sqlite_info(exports)
	testing.expect_value(t, info.open, 0)

	// A second open of an open session.
	answer, info, error = sqlite_open(exports, {fresh = 1, page_size = 4096}, database)
	if testing.expect_value(t, answer.outcome, call_outcome.Call_Outcome.Succeeded) {
		testing.expect_value(t, info.open, 1)
		testing.expect_value(t, info.page_size, 4096)
		testing.expect_value(t, info.read_only, 0)
		answer, _, error = sqlite_open(exports, {fresh = 1}, database)
		expect_refusal(t, answer, error, .Wrong_State, .State, 0, SQLITE_OPERATION_OPEN)
		closed, _ := sqlite_close(exports, database)
		testing.expect_value(t, closed.outcome, call_outcome.Call_Outcome.Succeeded)
	}
}

@(test)
sqlite_refuses_bad_sql_and_small_outputs :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Sqlite)
	if !ok {
		return
	}
	defer package_unload(loaded)
	exports := sqlite_exports(loaded)
	database := make([]u8, 1 << 20)
	defer delete(database)
	buffers := sqlite_buffers_make()
	defer sqlite_buffers_delete(buffers)
	opened, _, _ := sqlite_open(exports, {fresh = 1}, database)
	if !testing.expect_value(t, opened.outcome, call_outcome.Call_Outcome.Succeeded) {
		return
	}
	created := sqlite_execute(exports, "CREATE TABLE note(id INTEGER PRIMARY KEY, body TEXT);", database, buffers)
	sqlite_expect_success(t, created)

	// An empty text, and a text with no statement.
	result := sqlite_execute(exports, "", database, buffers)
	expect_refusal(t, result.answer, result.error, .Argument_Refused, .Empty, 1, SQLITE_OPERATION_EXECUTE)
	result = sqlite_execute(exports, "  -- nothing\n ; /* still nothing */ ", database, buffers)
	expect_refusal(t, result.answer, result.error, .Argument_Refused, .Empty, 1, SQLITE_OPERATION_EXECUTE)
	testing.expect_value(t, result.summary_count, 0)

	// A zero byte inside the text.
	result = sqlite_execute(exports, "SELECT 1;\x00DROP TABLE note;", database, buffers)
	expect_refusal(t, result.answer, result.error, .Argument_Refused, .Bad_Value, 1, SQLITE_OPERATION_EXECUTE)
	testing.expect_value(t, result.error.value, 9)

	// A database place smaller than the database.
	result = sqlite_execute(exports, "SELECT 1;", database[:int(created.summary.database_bytes) - 1], buffers)
	expect_refusal(t, result.answer, result.error, .Argument_Refused, .Too_Small, 2, SQLITE_OPERATION_EXECUTE)
	testing.expect_value(t, result.error.limit, i64(created.summary.database_bytes))

	// Too few columns: nothing is written, and the record names the columns.
	wide := strings.builder_make(context.temp_allocator)
	strings.write_string(&wide, "WITH r(v) AS (VALUES (100), (200)) SELECT ")
	for column in 0 ..< 65 {
		fmt.sbprintf(&wide, "%sv + %d AS c%d", column > 0 ? ", " : "", column, column)
	}
	strings.write_string(&wide, " FROM r ORDER BY v;")
	narrow := buffers
	narrow.columns = buffers.columns[:64]
	result = sqlite_execute(exports, strings.to_string(wide), database, narrow)
	expect_refusal(t, result.answer, result.error, .Budget_Or_Capacity_Exhausted, .Too_Small, 3, SQLITE_OPERATION_EXECUTE)
	testing.expect_value(t, result.error.value, 64)
	testing.expect_value(t, result.error.limit, 65)
	testing.expect_value(t, len(result.columns), 0)
	testing.expect_value(t, len(result.cells), 0)
	// With room for each column, the cells of row 1 start at column 0.
	narrow.columns = buffers.columns[:65]
	result = sqlite_execute(exports, strings.to_string(wide), database, narrow)
	if sqlite_expect_success(t, result) {
		testing.expect_value(t, result.summary.column_count, 65)
		testing.expect_value(t, result.summary.row_count, 2)
		testing.expect_value(t, len(result.columns), 65)
		testing.expect_value(t, len(result.cells), 130)
		testing.expect_value(t, result.cells[0].integer_or_bits, 100)
		testing.expect_value(t, result.cells[64].integer_or_bits, 164)
		testing.expect_value(t, result.cells[65].row_index, 1)
		testing.expect_value(t, result.cells[65].column_index, 0)
		testing.expect_value(t, result.cells[65].integer_or_bits, 200)
	}

	// Too few cells: no row is written, not even the rows that fit.
	small := buffers
	small.cells = buffers.cells[:5]
	result = sqlite_execute(exports, "WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 10) SELECT i, i * 10 FROM n;", database, small)
	expect_refusal(t, result.answer, result.error, .Budget_Or_Capacity_Exhausted, .Too_Small, 4, SQLITE_OPERATION_EXECUTE)
	testing.expect_value(t, result.error.value, 5)
	testing.expect_value(t, result.error.limit, 20)
	testing.expect_value(t, len(result.cells), 0)
	testing.expect_value(t, len(result.columns), 0)

	// Too few payload bytes.
	small = buffers
	small.payload = buffers.payload[:3]
	result = sqlite_execute(exports, "SELECT 'abcdef', X'0102';", database, small)
	expect_refusal(t, result.answer, result.error, .Budget_Or_Capacity_Exhausted, .Too_Small, 5, SQLITE_OPERATION_EXECUTE)
	testing.expect_value(t, result.error.value, 3)
	testing.expect_value(t, result.error.limit, 8)
	testing.expect_value(t, len(result.payload), 0)

	// An answer that does not fit changes nothing: the insert of a
	// RETURNING statement is undone.
	small = buffers
	small.cells = buffers.cells[:0]
	result = sqlite_execute(exports, "INSERT INTO note(body) VALUES ('kept?') RETURNING id;", database, small)
	expect_refusal(t, result.answer, result.error, .Budget_Or_Capacity_Exhausted, .Too_Small, 4, SQLITE_OPERATION_EXECUTE)
	result = sqlite_execute(exports, "SELECT count(*) FROM note;", database, buffers)
	if sqlite_expect_success(t, result) {
		testing.expect_value(t, result.cells[0].integer_or_bits, 0)
	}

	// No room for the summary.
	{
		error: errors.Error_Record
		text := text_of("SELECT 1;")
		database_place := place_read(database)
		columns := place_of_records(buffers.columns)
		cells := place_of_records(buffers.cells)
		payload := place_append(buffers.payload)
		diagnostic := place_append(buffers.diagnostic)
		summary := place_of_records([]Sqlite_Query_Summary{})
		answer := exports.session_execute(&text, &database_place, &columns, &cells, &payload, &diagnostic, &summary, &error)
		expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Too_Small, 7, SQLITE_OPERATION_EXECUTE)
		testing.expect_value(t, columns.count, 0)
		info := place_of_records([]Sqlite_Session_Info{})
		answer = exports.session_info(&info, &error)
		expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Too_Small, 1, SQLITE_OPERATION_INFO)
	}

	// A syntax error, and a last diagnostic that does not fit.
	result = sqlite_execute(exports, "SELEC 1;", database, buffers)
	expect_refusal(t, result.answer, result.error, .Argument_Refused, .Bad_Value, 1, SQLITE_OPERATION_EXECUTE)
	testing.expect_value(t, result.error.found, i64(Sqlite_Result_Code.Error))
	testing.expect_value(t, result.error.value, 0)
	testing.expect_value(t, result.error.limit, 8)
	testing.expect(t, strings.contains(result.diagnostic, "syntax error"), "the diagnostic names the syntax error")
	{
		error: errors.Error_Record
		tiny: [4]u8
		place := place_append(tiny[:])
		answer := exports.session_last_diagnostic(&place, &error)
		expect_refusal(t, answer, error, .Budget_Or_Capacity_Exhausted, .Too_Small, 1, SQLITE_OPERATION_LAST_DIAGNOSTIC)
		testing.expect_value(t, error.value, 4)
		testing.expect_value(t, error.limit, i64(len(result.diagnostic)))
		testing.expect_value(t, place.count, 0)
	}
	// A diagnostic place too small for the message stays empty.
	small = buffers
	small.diagnostic = buffers.diagnostic[:4]
	result = sqlite_execute(exports, "SELEC 1;", database, small)
	expect_refusal(t, result.answer, result.error, .Argument_Refused, .Bad_Value, 1, SQLITE_OPERATION_EXECUTE)
	testing.expect_value(t, result.diagnostic, "")

	sqlite_expect_integrity(t, exports, database, buffers)
	closed, _ := sqlite_close(exports, database)
	testing.expect_value(t, closed.outcome, call_outcome.Call_Outcome.Succeeded)
}

@(test)
sqlite_runs_typed_queries_and_reopens_over_synced_bytes :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Sqlite)
	if !ok {
		return
	}
	defer package_unload(loaded)
	exports := sqlite_exports(loaded)
	database := make([]u8, 4 << 20)
	defer delete(database)
	buffers := sqlite_buffers_make()
	defer sqlite_buffers_delete(buffers)
	store := make([dynamic]u8)
	defer delete(store)

	opened, _, _ := sqlite_open(exports, {fresh = 1, page_size = 4096}, database)
	if !testing.expect_value(t, opened.outcome, call_outcome.Call_Outcome.Succeeded) {
		return
	}

	// Typed values: NULL, INTEGER, REAL, TEXT with delimiters, BLOB, and a
	// column name longer than its field.
	result := sqlite_execute(exports, "CREATE TABLE typed(id INTEGER PRIMARY KEY, label TEXT, score REAL, raw BLOB, note TEXT);", database, buffers)
	sqlite_expect_success(t, result)
	testing.expect(t, result.summary.dirty_pages > 0, "CREATE TABLE dirties pages")
	testing.expect_value(t, result.summary.has_rows, 0)
	sqlite_sync(t, exports, database, &store, result.summary.database_bytes)

	result = sqlite_execute(exports, "INSERT INTO typed(id, label, score, raw, note) VALUES (1, 'a|b\nc\"d''e é', -12.75, X'000102FF7F', NULL), (2, '', 0.0, X'', 'ok');", database, buffers)
	sqlite_expect_success(t, result)
	testing.expect_value(t, result.summary.changes, 2)

	result = sqlite_execute(exports, "SELECT id, label, score, raw, note, 1 AS very_long_column_name_that_definitely_exceeds_sixty_four_utf8_bytes_for_truncation_test FROM typed ORDER BY id;", database, buffers)
	if sqlite_expect_success(t, result) && testing.expect_value(t, len(result.cells), 12) {
		testing.expect_value(t, result.answer.value, 2)
		testing.expect_value(t, result.summary.column_count, 6)
		testing.expect_value(t, result.summary.row_count, 2)
		testing.expect_value(t, result.summary.has_rows, 1)
		testing.expect_value(t, len(result.columns), 6)
		testing.expect_value(t, result.columns[0].declared_kind, Sqlite_Value_Kind.Integer)
		testing.expect_value(t, result.columns[1].declared_kind, Sqlite_Value_Kind.Text)
		testing.expect_value(t, result.columns[2].declared_kind, Sqlite_Value_Kind.Real_Bits)
		testing.expect_value(t, result.columns[3].declared_kind, Sqlite_Value_Kind.Blob)
		testing.expect_value(t, string(result.columns[1].name[:result.columns[1].name_length]), "label")
		testing.expect_value(t, result.columns[5].name_length, 64)
		testing.expect_value(t, result.columns[5].name_truncated, 1)
		testing.expect_value(t, result.cells[0].value_kind, Sqlite_Value_Kind.Integer)
		testing.expect_value(t, result.cells[0].integer_or_bits, 1)
		testing.expect_value(t, result.cells[1].value_kind, Sqlite_Value_Kind.Text)
		testing.expect_value(t, sqlite_cell_text(result.cells[1], result.payload), "a|b\nc\"d'e é")
		testing.expect_value(t, result.cells[2].value_kind, Sqlite_Value_Kind.Real_Bits)
		testing.expect_value(t, sqlite_cell_real(result.cells[2]), -12.75)
		testing.expect_value(t, result.cells[3].value_kind, Sqlite_Value_Kind.Blob)
		testing.expect_value(t, result.cells[3].integer_or_bits, 5)
		blob := result.payload[result.cells[3].payload_offset:][:result.cells[3].payload_length]
		testing.expectf(t, slice.equal(blob, []u8{0x00, 0x01, 0x02, 0xFF, 0x7F}), "the blob is %v", blob)
		testing.expect_value(t, result.cells[4].value_kind, Sqlite_Value_Kind.Null)
		// An empty text is not NULL, and an empty blob has no byte.
		testing.expect_value(t, result.cells[7].value_kind, Sqlite_Value_Kind.Text)
		testing.expect_value(t, result.cells[7].payload_length, 0)
		testing.expect_value(t, result.cells[9].value_kind, Sqlite_Value_Kind.Blob)
		testing.expect_value(t, result.cells[9].integer_or_bits, 0)
		testing.expect_value(t, sqlite_cell_text(result.cells[10], result.payload), "ok")
	}

	// A blob of each byte value passes intact.
	{
		hex := strings.builder_make(context.temp_allocator)
		expected := make([]u8, 4096, context.temp_allocator)
		strings.write_string(&hex, "INSERT INTO typed(id, raw) VALUES (3, X'")
		for &value, index in expected {
			value = u8(index * 7 + index / 256)
			fmt.sbprintf(&hex, "%02X", value)
		}
		strings.write_string(&hex, "');")
		sqlite_expect_success(t, sqlite_execute(exports, strings.to_string(hex), database, buffers))
		result = sqlite_execute(exports, "SELECT raw, length(raw) FROM typed WHERE id = 3;", database, buffers)
		if sqlite_expect_success(t, result) && testing.expect_value(t, len(result.cells), 2) {
			testing.expect_value(t, result.cells[0].payload_length, 4096)
			testing.expect(t, slice.equal(result.payload[result.cells[0].payload_offset:][:result.cells[0].payload_length], expected), "the blob of 4096 bytes is intact")
			testing.expect_value(t, result.cells[1].integer_or_bits, 4096)
		}
	}

	// The answer is the one of the last statement that gives rows.
	result = sqlite_execute(exports, "SELECT 111 AS a; SELECT 222 AS b, 'second' AS c;", database, buffers)
	if sqlite_expect_success(t, result) && testing.expect_value(t, len(result.cells), 2) {
		testing.expect_value(t, result.summary.column_count, 2)
		testing.expect_value(t, result.summary.row_count, 1)
		testing.expect_value(t, result.cells[0].integer_or_bits, 222)
		testing.expect_value(t, sqlite_cell_text(result.cells[1], result.payload), "second")
	}

	// A text whose second statement fails changes nothing.
	sqlite_sync(t, exports, database, &store, result.summary.database_bytes)
	bad_sql := "UPDATE typed SET label = 'SHOULD_ROLLBACK' WHERE id = 1;\nSELEC broken;"
	result = sqlite_execute(exports, bad_sql, database, buffers)
	expect_refusal(t, result.answer, result.error, .Argument_Refused, .Bad_Value, 1, SQLITE_OPERATION_EXECUTE)
	testing.expect_value(t, result.error.value, i64(strings.index(bad_sql, "SELEC")))
	testing.expect_value(t, result.error.limit, i64(len(bad_sql)))
	testing.expect(t, strings.contains(result.diagnostic, "syntax error"), "the diagnostic names the syntax error")
	{
		error: errors.Error_Record
		text: [512]u8
		place := place_append(text[:])
		answer := exports.session_last_diagnostic(&place, &error)
		testing.expect_value(t, answer.outcome, call_outcome.Call_Outcome.Succeeded)
		testing.expect_value(t, answer.value, i64(place.count))
		testing.expect_value(t, string(text[:place.count]), result.diagnostic)
	}
	result = sqlite_execute(exports, "SELECT label FROM typed WHERE id = 1;", database, buffers)
	if sqlite_expect_success(t, result) {
		testing.expect_value(t, sqlite_cell_text(result.cells[0], result.payload), "a|b\nc\"d'e é")
	}

	// A transaction that the text opens and does not end is rolled back.
	result = sqlite_execute(exports, "BEGIN; INSERT INTO typed(id) VALUES (50); SELEC;", database, buffers)
	expect_refusal(t, result.answer, result.error, .Argument_Refused, .Bad_Value, 1, SQLITE_OPERATION_EXECUTE)
	result = sqlite_execute(exports, "SELECT count(*) FROM typed WHERE id = 50;", database, buffers)
	if sqlite_expect_success(t, result) {
		testing.expect_value(t, result.cells[0].integer_or_bits, 0)
	}
	// A committed change before the failure is a partial change.
	result = sqlite_execute(exports, "INSERT INTO typed(id) VALUES (60); PRAGMA user_version = 7; SELEC;", database, buffers)
	expect_refusal(t, result.answer, result.error, .Stopped_After_A_Partial_Change, .Bad_Value, 1, SQLITE_OPERATION_EXECUTE)
	result = sqlite_execute(exports, "DELETE FROM typed WHERE id = 60;", database, buffers)
	if sqlite_expect_success(t, result) {
		testing.expect_value(t, result.summary.changes, 1)
	}

	// The savepoints of the text run as written.
	result = sqlite_execute(exports, "INSERT INTO typed(id, label, score, raw, note) VALUES (99, 'sp', 1.0, X'', NULL); SAVEPOINT user_sp; DELETE FROM typed WHERE id = 99; RELEASE user_sp;", database, buffers)
	sqlite_expect_success(t, result)

	// 10000 rows in one transaction.
	result = sqlite_execute(exports, "CREATE TABLE item(id INTEGER PRIMARY KEY, name TEXT UNIQUE NOT NULL, amount INTEGER); BEGIN; WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 10000) INSERT INTO item(id, name, amount) SELECT i, 'item-' || i, i * 3 FROM n; COMMIT;", database, buffers)
	sqlite_expect_success(t, result)
	testing.expect_value(t, result.summary.changes, 10000)
	size_before_vacuum := result.summary.database_bytes
	testing.expectf(t, size_before_vacuum > 64 << 10, "10000 rows give %d bytes", size_before_vacuum)
	sqlite_sync(t, exports, database, &store, size_before_vacuum)

	result = sqlite_execute(exports, "SELECT count(*) AS rows, sum(amount), max(name) FROM item;", database, buffers)
	if sqlite_expect_success(t, result) && testing.expect_value(t, len(result.cells), 3) {
		testing.expect_value(t, string(result.columns[0].name[:result.columns[0].name_length]), "rows")
		testing.expect_value(t, result.cells[0].integer_or_bits, 10000)
		testing.expect_value(t, result.cells[1].integer_or_bits, 3 * 50005000)
		testing.expect_value(t, sqlite_cell_text(result.cells[2], result.payload), "item-9999")
	}
	// 30000 cells do not fit 16384: the refusal names them.
	result = sqlite_execute(exports, "SELECT id, name, amount FROM item ORDER BY id;", database, buffers)
	expect_refusal(t, result.answer, result.error, .Budget_Or_Capacity_Exhausted, .Too_Small, 4, SQLITE_OPERATION_EXECUTE)
	testing.expect_value(t, result.error.limit, 30000)

	result = sqlite_execute(exports, "UPDATE item SET amount = amount + 1 WHERE id <= 10;", database, buffers)
	sqlite_expect_success(t, result)
	testing.expect_value(t, result.summary.changes, 10)
	result = sqlite_execute(exports, "DELETE FROM item WHERE id > 100;", database, buffers)
	sqlite_expect_success(t, result)
	testing.expect_value(t, result.summary.changes, 9900)
	result = sqlite_execute(exports, "VACUUM;", database, buffers)
	sqlite_expect_success(t, result)
	size_after_vacuum := result.summary.database_bytes
	testing.expectf(t, size_after_vacuum > 0 && size_after_vacuum < size_before_vacuum / 2, "VACUUM gives %d bytes from %d", size_after_vacuum, size_before_vacuum)
	sqlite_sync(t, exports, database, &store, size_after_vacuum)
	sqlite_expect_integrity(t, exports, database, buffers)
	closed, _ := sqlite_close(exports, database)
	testing.expect_value(t, closed.outcome, call_outcome.Call_Outcome.Succeeded)

	// Reopen over the synced bytes only: the ranges and the shrink lose nothing.
	reopened := make([]u8, 256 << 10)
	defer delete(reopened)
	if !testing.expect(t, len(store) <= len(reopened), "the synced database fits 256 KiB") {
		return
	}
	copy(reopened, store[:])
	answer, info, error := sqlite_open(exports, {read_only = 1, database_bytes = u64(len(store))}, reopened)
	if testing.expect_value(t, answer.outcome, call_outcome.Call_Outcome.Succeeded) {
		testing.expect_value(t, info.read_only, 1)
		testing.expect_value(t, info.dirty_pages, 0)
		testing.expect_value(t, info.database_bytes, u64(len(store)))
		sqlite_expect_integrity(t, exports, reopened, buffers)
		result = sqlite_execute(exports, "SELECT count(*), sum(amount) FROM item;", reopened, buffers)
		if sqlite_expect_success(t, result) {
			testing.expect_value(t, result.cells[0].integer_or_bits, 100)
			testing.expect_value(t, result.cells[1].integer_or_bits, 3 * 5050 + 10)
		}
		result = sqlite_execute(exports, "INSERT INTO item(name, amount) VALUES ('ro', 1);", reopened, buffers)
		expect_refusal(t, result.answer, result.error, .Grant_Or_Right_Missing, .No_Grant, 1, SQLITE_OPERATION_EXECUTE)
		testing.expect_value(t, result.error.found, i64(Sqlite_Result_Code.Readonly))
		closed, _ = sqlite_close(exports, reopened)
		testing.expect_value(t, closed.outcome, call_outcome.Call_Outcome.Succeeded)
	}
	answer, info, error = sqlite_open(exports, {database_bytes = u64(len(store))}, reopened)
	if testing.expectf(t, answer.outcome == .Succeeded, "the writable reopen gives %v %v", answer.outcome, error) {
		testing.expect_value(t, info.dirty_pages, 0)
		result = sqlite_execute(exports, "INSERT INTO item(name, amount) VALUES ('after-reopen', 1); SELECT count(*) FROM item;", reopened, buffers)
		if sqlite_expect_success(t, result) {
			testing.expect_value(t, result.cells[0].integer_or_bits, 101)
			testing.expect(t, result.summary.dirty_pages > 0, "the insert dirties pages")
		}
		sqlite_expect_integrity(t, exports, reopened, buffers)
		closed, _ = sqlite_close(exports, reopened)
		testing.expect_value(t, closed.outcome, call_outcome.Call_Outcome.Succeeded)
	}
	fmt.printfln("sqlite: %d bytes before VACUUM, %d bytes after", size_before_vacuum, size_after_vacuum)
}

@(test)
sqlite_refuses_a_query_past_its_heap :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Sqlite)
	if !ok {
		return
	}
	defer package_unload(loaded)
	exports := sqlite_exports(loaded)
	buffers := sqlite_buffers_make()
	defer sqlite_buffers_delete(buffers)
	database := make([]u8, 64 << 10)
	defer delete(database)
	opened, _, _ := sqlite_open(exports, {fresh = 1, heap_bytes = 64 << 10}, database)
	if !testing.expect_value(t, opened.outcome, call_outcome.Call_Outcome.Succeeded) {
		return
	}
	result := sqlite_execute(exports, "WITH RECURSIVE n(i, s) AS (SELECT 1, printf('%01000d', 1) UNION ALL SELECT i + 1, s || printf('%01000d', i) FROM n WHERE i < 500) SELECT sum(length(s)) FROM n;", database, buffers)
	expect_refusal(t, result.answer, result.error, .Budget_Or_Capacity_Exhausted, .Full, 0, SQLITE_OPERATION_EXECUTE)
	testing.expect_value(t, result.error.value, 64 << 10)
	// The session stays usable after the refusal.
	result = sqlite_execute(exports, "SELECT 40 + 2;", database, buffers)
	if sqlite_expect_success(t, result) {
		testing.expect_value(t, result.cells[0].integer_or_bits, 42)
	}
	closed, _ := sqlite_close(exports, database)
	testing.expect_value(t, closed.outcome, call_outcome.Call_Outcome.Succeeded)
}

@(test)
sqlite_grows_the_database_place_between_calls :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Sqlite)
	if !ok {
		return
	}
	defer package_unload(loaded)
	exports := sqlite_exports(loaded)
	buffers := sqlite_buffers_make()
	defer sqlite_buffers_delete(buffers)
	small := make([]u8, 12 << 10)
	defer delete(small)
	opened, _, _ := sqlite_open(exports, {fresh = 1}, small)
	if !testing.expect_value(t, opened.outcome, call_outcome.Call_Outcome.Succeeded) {
		return
	}
	sqlite_expect_success(t, sqlite_execute(exports, "CREATE TABLE big(x TEXT);", small, buffers))
	insert := "WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 200) INSERT INTO big(x) SELECT printf('%0200d', i) FROM n;"
	result := sqlite_execute(exports, insert, small, buffers)
	expect_refusal(t, result.answer, result.error, .Budget_Or_Capacity_Exhausted, .Full, 2, SQLITE_OPERATION_EXECUTE)
	testing.expect_value(t, result.error.value, 12 << 10)
	testing.expect_value(t, result.error.found, i64(Sqlite_Result_Code.Full))
	// The caller grows its memory and lends the larger place on the next call:
	// the module kept no pointer to the first one.
	large := make([]u8, 256 << 10)
	defer delete(large)
	copy(large, small)
	result = sqlite_execute(exports, insert, large, buffers)
	if sqlite_expect_success(t, result) {
		testing.expect_value(t, result.summary.changes, 200)
		testing.expect(t, result.summary.database_bytes > 12 << 10, "the database grew past the first place")
	}
	sqlite_expect_integrity(t, exports, large, buffers)
	closed, _ := sqlite_close(exports, large)
	testing.expect_value(t, closed.outcome, call_outcome.Call_Outcome.Succeeded)
}
