#+build !freestanding
// The test of the module of Lua: the edges and the refusals first, then
// scripts of each library, their output, their status and their diagnostic.
package lexpkgs_tests

import "core:fmt"
import "core:strings"
import "core:testing"
import "modus:contract/errors"
import module "modus:contract/module"

// The status of a run (enum Run_Status of lua.manifest).
Lua_Run_Status :: enum u8 {
	Ok            = 0,
	Syntax_Error  = 1,
	Runtime_Error = 2,
	Memory_Error  = 3,
	Handler_Error = 4,
}

Lua_Run_Summary :: struct {
	status:                 Lua_Run_Status,
	output_cut:             u8,
	diagnostic_cut:         u8,
	reserved:               [5]u8,
	output_bytes:           u64,
	diagnostic_bytes:       u64,
	heap_bytes_after_close: u64,
}
#assert(size_of(Lua_Run_Summary) == 32)

Lua_Run :: proc "c" (script: ^Text, output: ^module.Table_Place, diagnostic: ^module.Table_Place, arena: ^module.Table_Place, summary: ^module.Table_Place, error: ^errors.Error_Record) -> Answer

// Plan value: the arena of each script of the test; the largest builds a
// table of 20000 rows.
LUA_TEST_ARENA_BYTES :: 16 << 20
// Plan value: the output and the diagnostic of each script of the test.
LUA_TEST_OUTPUT_BYTES :: 8192
LUA_TEST_DIAGNOSTIC_BYTES :: 1024

Lua_Result :: struct {
	answer:     Answer,
	error:      errors.Error_Record,
	summary:    Lua_Run_Summary,
	output:     string,
	diagnostic: string,
}

lua_run_script :: proc(run: Lua_Run, script: string, arena: []u8, output_bytes := LUA_TEST_OUTPUT_BYTES, diagnostic_bytes := LUA_TEST_DIAGNOSTIC_BYTES) -> (result: Lua_Result) {
	output := make([]u8, output_bytes, context.temp_allocator)
	diagnostic := make([]u8, diagnostic_bytes, context.temp_allocator)
	summary: [1]Lua_Run_Summary
	text := text_of(script)
	output_place := place_append(output)
	diagnostic_place := place_append(diagnostic)
	arena_place := place_read(arena)
	summary_place := place_of_records(summary[:])
	result.answer = run(&text, &output_place, &diagnostic_place, &arena_place, &summary_place, &result.error)
	if result.answer.outcome == .Succeeded {
		result.summary = summary[0]
		result.output = string(output[:min(output_place.count, u64(len(output)))])
		result.diagnostic = string(diagnostic[:min(diagnostic_place.count, u64(len(diagnostic)))])
	}
	return
}

// Each script and the output of its print.
LUA_SCRIPTS := [?][2]string {
	{"print(1 + 2, 7 // 2, 7 % 3, -7 // 2, 2^10, 10 / 4, 3 == 3.0, math.maxinteger + 1 == math.mininteger, 1e15, 2^53, 0x10, 1/0, -1/0)", "3\t3\t1\t-4\t1024.0\t2.5\ttrue\ttrue\t1e+15\t9.007199254741e+15\t16\tinf\t-inf\n"},
	{"local function counter() local n = 0 return function() n = n + 1 return n end end local a, b = counter(), counter() a() a() print(a(), b())", "3\t1\n"},
	{"local t = {5, 3, 9, 1, 7} table.sort(t) print(table.concat(t, ',')) table.sort(t, function(x, y) return x > y end) print(table.concat(t, ',')) local m = {} for i = 1, 1000 do m['k' .. i] = i end local s = 0 for _, v in pairs(m) do s = s + v end print(#t, s, select('#', table.unpack({1, 2, nil, 4}, 1, 4)), table.remove(t), next({}))", "1,3,5,7,9\n9,7,5,3,1\n5\t500500\t4\t1\tnil\n"},
	{"local V = {} V.__index = V V.__add = function(a, b) return setmetatable({x = a.x + b.x}, V) end V.__eq = function(a, b) return a.x == b.x end V.__lt = function(a, b) return a.x < b.x end V.__tostring = function(v) return 'V(' .. v.x .. ')' end V.__call = function(v, k) return v.x * k end V.__len = function() return 42 end function V.double(v) return v.x * 2 end local a, b = setmetatable({x = 1}, V), setmetatable({x = 2}, V) print(tostring(a + b), a + b == setmetatable({x = 3}, V), a < b, a(10), #a, b:double(), rawequal(a, a))", "V(3)\ttrue\ttrue\t10\t42\t4\ttrue\n"},
	{"local gen = coroutine.wrap(function() for i = 1, 3 do coroutine.yield(i * i) end return 'done' end) print(gen(), gen(), gen(), gen()) local co = coroutine.create(function(a) local b = coroutine.yield(a + 1) error('inside ' .. b, 0) end) print(coroutine.resume(co, 1)) print(coroutine.resume(co, 'x')) print(coroutine.status(co), coroutine.isyieldable())", "1\t4\t9\tdone\ntrue\t2\nfalse\tinside x\ndead\tfalse\n"},
	{"print(pcall(error, 'boom', 0)) print(pcall(error, {code = 42})) local ok, e = pcall(function() return nil + 1 end) print(ok, e:find('attempt to perform arithmetic') ~= nil) print(select(2, xpcall(function() error('deep', 0) end, function(m) return 'handled ' .. m end))) local depth = 0 local function nest(n) if n == 0 then error('bottom', 0) end local ok2, err = pcall(nest, n - 1) depth = depth + 1 error(err, 0) end print(pcall(nest, 50), depth)", "false\tboom\nfalse\ttable: "},
	{"print(string.format('%5.2f|%d|%s|%q|%x|%g|%-4s|%03d', 3.14159, 42, 'hi', 'a\\nb', 255, 0.1, 'ab', 7)) print(('hello world'):gsub('o', '0')) print(string.find('modus kernel', 'ker'), string.match('key=value', '(%w+)=(%w+)')) local words = {} for w in string.gmatch('one two three', '%a+') do words[#words + 1] = w:upper() end print(table.concat(words, '-'), string.rep('ab', 3, ','), string.byte('A'), string.char(72, 105), ('x'):rep(0) == '', #string.pack('i4', 7), string.unpack('i4', string.pack('i4', -5)))", " 3.14|42|hi|\"a\\\nb\"|ff|0.1|ab  |007\nhell0 w0rld\t2\n7\tkey\tvalue\nONE-TWO-THREE\tab,ab,ab\t65\tHi\ttrue\t4\t-5\t5\n"},
	{"print(math.sqrt(2), math.sin(math.pi / 6), math.cos(0), math.floor(3.7), math.ceil(-3.7), math.huge, math.pi) print(string.format('%.14g', math.exp(1)), math.log(8, 2), math.log(100, 10), math.log(1), math.fmod(7, 3), math.type(1), math.type(1.0), math.type('1'), math.tointeger(3.0), math.abs(math.mininteger), math.ult(1, -1), math.atan(1, 1) * 4 == math.pi, 2^0.5 == math.sqrt(2), 8^(1/3))", "1.4142135623731\t0.5\t1.0\t3\t-3\tinf\t3.1415926535898\n2.718281828459\t3.0\t2.0\t0.0\t1\tinteger\tfloat\tnil\t3\t-9223372036854775808\ttrue\ttrue\ttrue\t2.0\n"},
	{"print(utf8.char(72, 228, 8364, 128512), utf8.len('häé'), #utf8.char(8364)) for p, c in utf8.codes('aé') do print(p, c) end", "Hä€😀\t3\t3\n1\t97\n2\t233\n"},
	{"local t = {} for i = 1, 20000 do t[i] = {i, tostring(i)} end t = nil collectgarbage() local before = collectgarbage('count') local s = {} for i = 1, 1000 do s[#s + 1] = string.rep('x', i % 50) end print(collectgarbage('count') > before, #s, type(collectgarbage('count')))", "true\t1000\tnumber\n"},
}

@(test)
lua_builds_freestanding :: proc(t: ^testing.T) {
	expect_freestanding(t, .Lua)
}

@(test)
lua_refuses_bad_arguments :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Lua)
	if !ok {
		return
	}
	defer package_unload(loaded)
	run := Lua_Run(export_of(loaded, "lua_run"))
	operation := export_number(loaded, "lua_run")
	arena := make([]u8, LUA_TEST_ARENA_BYTES)
	defer delete(arena)

	// An empty script, and a script with no address.
	result := lua_run_script(run, "", arena)
	expect_refusal(t, result.answer, result.error, .Argument_Refused, .Empty, 1, operation)
	output := make([]u8, 64, context.temp_allocator)
	diagnostic := make([]u8, 64, context.temp_allocator)
	summary: [1]Lua_Run_Summary
	error: errors.Error_Record
	no_text := Text{nil, 8}
	output_place := place_append(output)
	diagnostic_place := place_append(diagnostic)
	arena_place := place_read(arena)
	summary_place := place_of_records(summary[:])
	answer := run(&no_text, &output_place, &diagnostic_place, &arena_place, &summary_place, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Bad_Address, 1, operation)

	// A place with no address and a capacity names no memory.
	text := text_of("print(1)")
	no_memory := module.Table_Place{0, 0, 16}
	answer = run(&text, &no_memory, &diagnostic_place, &arena_place, &summary_place, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Bad_Address, 2, operation)
	answer = run(&text, &output_place, &no_memory, &arena_place, &summary_place, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Bad_Address, 3, operation)
	answer = run(&text, &output_place, &diagnostic_place, &arena_place, &no_memory, &error)
	expect_refusal(t, answer, error, .Argument_Refused, .Bad_Address, 5, operation)
	testing.expect_value(t, output_place.count, 0)

	// An arena of no byte, an arena too small for a state, and an arena that
	// holds a state but not its libraries.
	for arena_bytes in ([?]int{0, 512, 4096}) {
		result = lua_run_script(run, "print(1)", arena[:arena_bytes])
		if expect_refusal(t, result.answer, result.error, .Budget_Or_Capacity_Exhausted, .Full, 4, operation) {
			testing.expect_value(t, result.error.value, i64(arena_bytes))
		}
	}
}

@(test)
lua_runs_scripts_with_its_libraries :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Lua)
	if !ok {
		return
	}
	defer package_unload(loaded)
	run := Lua_Run(export_of(loaded, "lua_run"))
	arena := make([]u8, LUA_TEST_ARENA_BYTES)
	defer delete(arena)
	for script, index in LUA_SCRIPTS {
		result := lua_run_script(run, script[0], arena)
		if !testing.expectf(t, result.answer.outcome == .Succeeded, "script %d: %v %v", index, result.answer, result.error) {
			continue
		}
		testing.expectf(t, result.summary.status == .Ok, "script %d: status %v, %s", index, result.summary.status, result.diagnostic)
		if index == 5 {
			// A table has an address in its name: compare up to it.
			testing.expectf(t, strings.has_prefix(result.output, script[1]), "script %d: the output is %q", index, result.output)
			testing.expectf(t, strings.has_suffix(result.output, "\nfalse\ttrue\nhandled deep\nfalse\t50\n"), "script %d: the output is %q", index, result.output)
		} else {
			testing.expectf(t, result.output == script[1], "script %d: the output is %q, not %q", index, result.output, script[1])
		}
		testing.expect_value(t, result.answer.value, i64(len(result.output)))
		testing.expect_value(t, result.summary.output_bytes, u64(len(result.output)))
		testing.expect_value(t, result.summary.output_cut, 0)
		testing.expect_value(t, result.diagnostic, "")
		testing.expectf(t, result.summary.heap_bytes_after_close == 0, "script %d: lua_close left %d bytes in use", index, result.summary.heap_bytes_after_close)
	}

	// The libraries that reach the host are not there.
	result := lua_run_script(run, "print(io, os, package, require, dofile ~= nil, loadfile ~= nil)", arena)
	testing.expect_value(t, result.output, "nil\tnil\tnil\tnil\ttrue\ttrue\n")
	// A binary chunk is refused: the mode of the load is text.
	result = lua_run_script(run, "print(load(string.dump(function() end)))", arena)
	testing.expectf(t, strings.has_prefix(result.output, "nil\tattempt to load a binary chunk"), "load refuses a binary chunk: %q", result.output)
	result = lua_run_script(run, "print(load('return 1 + 1')(), load('x =', 'chunk'))", arena)
	testing.expect_value(t, result.output, "2\tnil\t[string \"chunk\"]:1: unexpected symbol near <eof>\n")
	result = lua_run_script(run, "\x1bLua", arena)
	testing.expect_value(t, result.summary.status, Lua_Run_Status.Syntax_Error)
	testing.expect(t, strings.contains(result.diagnostic, "binary chunk"), "the run refuses a binary chunk")
}

@(test)
lua_gives_the_status_of_a_failed_script :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Lua)
	if !ok {
		return
	}
	defer package_unload(loaded)
	run := Lua_Run(export_of(loaded, "lua_run"))
	arena := make([]u8, LUA_TEST_ARENA_BYTES)
	defer delete(arena)

	// The status is a result of the run: the call succeeds and gives the
	// diagnostic with it.
	result := lua_run_script(run, "print('a' ..)", arena)
	testing.expect_value(t, result.answer.outcome, .Succeeded)
	testing.expect_value(t, result.summary.status, Lua_Run_Status.Syntax_Error)
	testing.expectf(t, result.diagnostic == "script:1: unexpected symbol near ')'", "the message of a syntax error is %q", result.diagnostic)
	testing.expect_value(t, result.output, "")
	testing.expect_value(t, result.summary.diagnostic_bytes, u64(len(result.diagnostic)))
	testing.expect_value(t, result.summary.heap_bytes_after_close, 0)

	result = lua_run_script(run, "print('before') error('stopped here')", arena)
	testing.expect_value(t, result.summary.status, Lua_Run_Status.Runtime_Error)
	testing.expect_value(t, result.output, "before\n")
	testing.expect_value(t, result.diagnostic, "script:1: stopped here")
	testing.expect_value(t, result.summary.heap_bytes_after_close, 0)

	result = lua_run_script(run, "error({})", arena)
	testing.expect_value(t, result.summary.status, Lua_Run_Status.Runtime_Error)
	testing.expect_value(t, result.diagnostic, "(an error object that is not a string)")

	// A memory error during the run: the heap is empty after lua_close.
	result = lua_run_script(run, "local t = {} for i = 1, 1e9 do t[i] = ('x'):rep(100) .. i end", arena[:1 << 20])
	testing.expect_value(t, result.answer.outcome, .Succeeded)
	testing.expect_value(t, result.summary.status, Lua_Run_Status.Memory_Error)
	testing.expect_value(t, result.diagnostic, "not enough memory")
	testing.expect_value(t, result.summary.heap_bytes_after_close, 0)

	// An error in the error handler of xpcall ends inside the script: the
	// status of the protected call is LUA_ERRERR, and the script prints it.
	result = lua_run_script(run, "print(xpcall(error, function() error('again') end))", arena)
	testing.expect_value(t, result.summary.status, Lua_Run_Status.Ok)
	testing.expect(t, strings.has_prefix(result.output, "false\t"), "xpcall gives false when its handler fails")
}

@(test)
lua_cuts_an_output_too_small :: proc(t: ^testing.T) {
	loaded, ok := package_load(t, .Lua)
	if !ok {
		return
	}
	defer package_unload(loaded)
	run := Lua_Run(export_of(loaded, "lua_run"))
	arena := make([]u8, LUA_TEST_ARENA_BYTES)
	defer delete(arena)

	// The output keeps its start, and its count is the full output: the
	// Append rule of the module contract.
	output := make([]u8, 8, context.temp_allocator)
	diagnostic := make([]u8, 64, context.temp_allocator)
	summary: [1]Lua_Run_Summary
	error: errors.Error_Record
	text := text_of("print('0123456789')")
	output_place := place_append(output)
	diagnostic_place := place_append(diagnostic)
	arena_place := place_read(arena)
	summary_place := place_of_records(summary[:])
	answer := run(&text, &output_place, &diagnostic_place, &arena_place, &summary_place, &error)
	testing.expect_value(t, answer.outcome, .Succeeded)
	testing.expect_value(t, answer.value, 11)
	testing.expect_value(t, output_place.count, 11)
	testing.expect_value(t, string(output), "01234567")
	testing.expect_value(t, summary_place.count, 1)
	testing.expect_value(t, summary[0].status, Lua_Run_Status.Ok)
	testing.expect_value(t, summary[0].output_bytes, 11)
	testing.expect_value(t, summary[0].output_cut, 1)
	testing.expect_value(t, summary[0].diagnostic_cut, 0)

	// An output with no room: the run writes nothing and counts the output.
	result := lua_run_script(run, "print('x')", arena, output_bytes = 0)
	testing.expect_value(t, result.answer.value, 2)
	testing.expect_value(t, result.summary.output_cut, 1)

	// A diagnostic too small keeps the start of the message.
	result = lua_run_script(run, "error('a long message of the script', 0)", arena, diagnostic_bytes = 6)
	testing.expect_value(t, result.summary.status, Lua_Run_Status.Runtime_Error)
	testing.expect_value(t, result.diagnostic, "a long")
	testing.expect_value(t, result.summary.diagnostic_bytes, u64(len("a long message of the script")))
	testing.expect_value(t, result.summary.diagnostic_cut, 1)
	testing.expect_value(t, result.summary.output_cut, 0)

	// A summary with no room: the run counts its row and writes none.
	output_place = place_append(output)
	empty_summary := place_of_records(summary[:0])
	answer = run(&text, &output_place, &diagnostic_place, &arena_place, &empty_summary, &error)
	testing.expect_value(t, answer.outcome, .Succeeded)
	testing.expect_value(t, empty_summary.count, 1)

	// The streams start again at each run: a second run on the same module
	// gives its own output only.
	first := lua_run_script(run, "print('first')", arena)
	second := lua_run_script(run, "print('second')", arena)
	testing.expect_value(t, first.output, "first\n")
	testing.expect_value(t, second.output, "second\n")
	fmt.printfln("lua: the cut output keeps %d of %d bytes", len(output), summary[0].output_bytes)
}
