#+build !freestanding
// The harness of the tests of the C packages (src/md/c_packages.md, "The
// build and the test"). It reads the recipe of a package, compiles the
// pinned source, the glue and the thin libc of modus with the flags of a
// module of modus, links them into one relocatable object, refuses an
// undefined symbol, an instruction that reaches the host and a header of the
// host, converts the object with the converter of modus, and loads a copy of
// the module for each test.
package lexpkgs_tests

import "base:runtime"
import "core:fmt"
import "core:mem/virtual"
import "core:os"
import "core:slice"
import "core:strings"
import "core:sync"
import "core:testing"
import "modus:contract/call_outcome"
import "modus:contract/errors"
import module "modus:contract/module"
import build "modustool:build"

TESTS_FOLDER :: #directory

// The flags of each C file of a module of modus
// (src/md/infrastructure/outside_source.md of modus, "The compile of a C file").
MODULE_C_FLAGS := [?]string {
	"--target=x86_64-unknown-none-elf",
	"-std=gnu11",
	"-O2",
	"-ffreestanding",
	"-nostdinc",
	"-fPIC",
	"-fvisibility=hidden",
	"-fno-omit-frame-pointer",
	"-mno-omit-leaf-frame-pointer",
	"-mlong-double-64",
	"-fno-stack-protector",
	"-fno-stack-clash-protection",
	"-fcf-protection=none",
	"-fzero-call-used-regs=skip",
	"-U_FORTIFY_SOURCE",
	"-fno-asynchronous-unwind-tables",
	"-fno-unwind-tables",
	"-fno-common",
}

// The C files of the thin libc of modus that "runtime: thin_libc" adds.
THIN_LIBC_FILES := [?]string{"modus_thin_libc.c", "modus_thin_libc_memory.c", "modus_thin_libc_math.c"}
THIN_LIBC_FOLDER :: "src/outside/c_programs/thin_libc"

// The instructions that reach the host: a module runs none of them.
HOST_INSTRUCTIONS := [?]string{"syscall", "sysenter", "sysexit", "sysret", "int", "into", "in", "out", "ins", "outs", "hlt", "cli", "sti", "cpuid", "rdtsc", "rdtscp", "rdrand", "rdseed", "rdpid", "lgdt", "lidt", "wrmsr", "rdmsr", "invlpg", "swapgs", "iretq"}

// Plan value: the compiles that run at once.
COMPILES_AT_ONCE :: 16

Package :: enum {
	Zstd,
	Lua,
	Sqlite,
	Stb_Image,
	Stb_Image_Write,
	Stb_Truetype,
	Stb_Vorbis,
	Miniaudio,
}

PACKAGE_NAMES := [Package]string {
	.Zstd            = "zstd",
	.Lua             = "lua",
	.Sqlite          = "sqlite",
	.Stb_Image       = "stb_image",
	.Stb_Image_Write = "stb_image_write",
	.Stb_Truetype    = "stb_truetype",
	.Stb_Vorbis      = "stb_vorbis",
	.Miniaudio       = "miniaudio",
}

// The variable of the environment that names the patched root of the source
// of a package: the flake sets it from the recipe.
PACKAGE_SOURCE_VARIABLES := [Package]string {
	.Zstd            = "ZSTD_SOURCE",
	.Lua             = "LUA_SOURCE",
	.Sqlite          = "SQLITE_SOURCE",
	.Stb_Image       = "STB_IMAGE_SOURCE",
	.Stb_Image_Write = "STB_IMAGE_WRITE_SOURCE",
	.Stb_Truetype    = "STB_TRUETYPE_SOURCE",
	.Stb_Vorbis      = "STB_VORBIS_SOURCE",
	.Miniaudio       = "MINIAUDIO_SOURCE",
}

Recipe_Key :: enum {
	Recipe,
	Version,
	License,
	Source,
	Source_Hash,
	Unpack,
	Root,
	Runtime,
	Patch,
	Force_Include,
	Compile,
	Adapter,
	Manifest,
	Include,
	Define,
	Flag,
	Test,
}

RECIPE_KEY_WORDS := [Recipe_Key]string {
	.Recipe        = "recipe",
	.Version       = "version",
	.License       = "license",
	.Source        = "source",
	.Source_Hash   = "source_hash",
	.Unpack        = "unpack",
	.Root          = "root",
	.Runtime       = "runtime",
	.Patch         = "patch",
	.Force_Include = "force_include",
	.Compile       = "compile",
	.Adapter       = "adapter",
	.Manifest      = "manifest",
	.Include       = "include",
	.Define        = "define",
	.Flag          = "flag",
	.Test          = "test",
}

recipe_key_of_word :: proc(word: string) -> (key: Recipe_Key, known: bool) {
	for candidate in Recipe_Key {
		if RECIPE_KEY_WORDS[candidate] == word {
			return candidate, true
		}
	}
	return {}, false
}

// One C file of a module and the flags of its compile.
C_Unit :: struct {
	source: string,
	flags:  []string,
}

Module_Plan :: struct {
	units:          []C_Unit,
	manifest_text:  string,
	header_folders: []string,
}

Built_Module :: struct {
	file:                   []u8,
	problem:                string, // "" when each step passed.
	undefined_symbols:      string,
	host_instruction_lines: [dynamic]string,
	headers_outside:        [dynamic]string,
}

repository_folder :: proc() -> string {
	trimmed := strings.trim_right(TESTS_FOLDER, "/")
	slash := strings.last_index_byte(trimmed, '/')
	return trimmed[:slash]
}

environment_folder :: proc(name: string, allocator := context.temp_allocator) -> string {
	return strings.trim_right(os.get_env(name, allocator), "/")
}

// module_plan reads the recipe of a package. The paths of patch, adapter,
// manifest, include and force_include are relative to the folder of the
// package; the paths of compile are relative to the root of the source.
module_plan :: proc(name: string, source_root: string, allocator := context.temp_allocator) -> (plan: Module_Plan, problem: string) {
	context.allocator = allocator
	package_folder := strings.concatenate({repository_folder(), "/pkgs/", name})
	recipe_path := strings.concatenate({package_folder, "/", name, ".recipe"})
	recipe_text, recipe_error := os.read_entire_file(recipe_path, allocator)
	if recipe_error != nil {
		return {}, fmt.aprintf("cannot read the recipe %s", recipe_path)
	}
	modus := environment_folder("MODUS_SOURCE")
	headers := environment_folder("MODUS_C_HEADERS")
	if modus == "" || headers == "" {
		return {}, "the environment names no MODUS_SOURCE or no MODUS_C_HEADERS: enter the shell of the flake"
	}
	thin_libc := strings.concatenate({modus, "/", THIN_LIBC_FOLDER})
	glue := strings.concatenate({repository_folder(), "/glue"})

	recipe_flags := make([dynamic]string)
	include_flags := make([dynamic]string)
	forced := make([dynamic]string)
	compiled := make([dynamic]string)
	adapters := make([dynamic]string)
	manifest_path := ""
	runtime_thin_libc := false
	for line in strings.split_lines(string(recipe_text)) {
		trimmed := strings.trim_space(line)
		if trimmed == "" || strings.has_prefix(trimmed, "#") {
			continue
		}
		colon := strings.index(trimmed, ": ")
		key, known := recipe_key_of_word(trimmed[:max(colon, 0)])
		if colon <= 0 || !known {
			return {}, fmt.aprintf("%s: the line %q has no known key", recipe_path, trimmed)
		}
		value := trimmed[colon + 2:]
		in_package := strings.concatenate({package_folder, "/", value})
		switch key {
		case .Flag:
			append(&recipe_flags, value)
		case .Define:
			append(&recipe_flags, strings.concatenate({"-D", value}))
		case .Include:
			append(&include_flags, "-I", in_package)
		case .Force_Include:
			append(&forced, "-include", in_package)
		case .Compile:
			append(&compiled, strings.concatenate({source_root, "/", value}))
		case .Adapter:
			append(&adapters, in_package)
		case .Manifest:
			manifest_path = in_package
		case .Runtime:
			if value != "thin_libc" {
				return {}, fmt.aprintf("%s: the runtime %q is not thin_libc", recipe_path, value)
			}
			runtime_thin_libc = true
		case .Recipe, .Version, .License, .Source, .Source_Hash, .Unpack, .Root, .Patch, .Test:
		}
	}
	if !runtime_thin_libc {
		return {}, fmt.aprintf("%s names no runtime", recipe_path)
	}
	manifest_text, manifest_error := os.read_entire_file(manifest_path, allocator)
	if manifest_error != nil {
		return {}, fmt.aprintf("cannot read the manifest %q", manifest_path)
	}

	// The folders of the package and of modus come before the root of the
	// source, so a header of the thin libc wins over a header of the same
	// name there.
	common := make([dynamic]string)
	append(&common, ..MODULE_C_FLAGS[:])
	append(&common, ..recipe_flags[:])
	append(&common, ..include_flags[:])
	append(&common, "-I", package_folder, "-I", glue, "-I", headers, "-I", strings.concatenate({thin_libc, "/include"}), "-I", thin_libc)
	adapter_flags := make([dynamic]string)
	append(&adapter_flags, ..common[:])
	append(&adapter_flags, "-I", source_root)
	source_flags := make([dynamic]string)
	append(&source_flags, ..adapter_flags[:])
	append(&source_flags, ..forced[:])
	runtime_flags := make([dynamic]string)
	append(&runtime_flags, ..MODULE_C_FLAGS[:])
	append(&runtime_flags, "-I", strings.concatenate({thin_libc, "/include"}), "-I", thin_libc)

	units := make([dynamic]C_Unit)
	for source in compiled {
		append(&units, C_Unit{source, source_flags[:]})
	}
	for adapter in adapters {
		append(&units, C_Unit{adapter, adapter_flags[:]})
	}
	for file in THIN_LIBC_FILES {
		append(&units, C_Unit{strings.concatenate({thin_libc, "/", file}), runtime_flags[:]})
	}
	folders := make([]string, 5)
	folders[0] = package_folder
	folders[1] = glue
	folders[2] = headers
	folders[3] = thin_libc
	folders[4] = source_root
	return {units[:], string(manifest_text), folders}, ""
}

@(private = "file")
run_tool :: proc(command: []string, working_dir: string) -> (ok: bool, output: string) {
	state, stdout, stderr, error := os.process_exec({command = command, working_dir = working_dir}, context.allocator)
	if error != nil {
		return false, fmt.aprintf("cannot start %s: %v", command[0], error)
	}
	if state.success {
		return true, string(stdout)
	}
	return false, strings.concatenate({string(stdout), string(stderr)})
}

@(private = "file")
Running_Compile :: struct {
	process:    os.Process,
	source:     string,
	diagnostic: string,
}

@(private = "file")
build_folder_count: int

// module_build compiles, links, checks and converts the C of a plan into a
// module file. It gives the problem of the first step that failed.
module_build :: proc(plan: Module_Plan, result_allocator: runtime.Allocator) -> (built: Built_Module) {
	context.allocator = context.temp_allocator
	temp_base, _ := os.temp_dir(context.allocator)
	if temp_base == "" {
		temp_base = "/tmp"
	}
	work := fmt.aprintf("%s/lexpkgs_module_%d_%d", strings.trim_right(temp_base, "/"), os.get_pid(), sync.atomic_add(&build_folder_count, 1))
	_ = os.remove_all(work)
	if os.make_directory_all(work) != nil {
		built.problem = fmt.aprintf("cannot make %s", work)
		return
	}
	defer _ = os.remove_all(work)

	objects := make([dynamic]string)
	dependencies := make([dynamic]string)
	running := make([dynamic]Running_Compile)
	finish_oldest :: proc(running: ^[dynamic]Running_Compile, built: ^Built_Module) {
		oldest := running[0]
		ordered_remove(running, 0)
		state, error := os.process_wait(oldest.process)
		if built.problem == "" && (error != nil || !state.success) {
			diagnostic, _ := os.read_entire_file(oldest.diagnostic, context.allocator)
			built.problem = fmt.aprintf("clang refused %s:\n%s", oldest.source, string(diagnostic))
		}
	}
	for unit, index in plan.units {
		object := fmt.aprintf("%s/object_%d.o", work, index)
		dependency := fmt.aprintf("%s/object_%d.d", work, index)
		diagnostic := fmt.aprintf("%s/object_%d.txt", work, index)
		command := make([dynamic]string)
		append(&command, "clang")
		append(&command, ..unit.flags)
		append(&command, "-MD", "-MF", dependency, "-c", "-o", object, unit.source)
		diagnostic_file, create_error := os.create(diagnostic)
		if create_error != nil {
			built.problem = fmt.aprintf("cannot make %s", diagnostic)
			break
		}
		process, start_error := os.process_start({command = command[:], working_dir = work, stdout = diagnostic_file, stderr = diagnostic_file})
		os.close(diagnostic_file)
		if start_error != nil {
			built.problem = fmt.aprintf("cannot start clang: %v", start_error)
			break
		}
		append(&running, Running_Compile{process, unit.source, diagnostic})
		append(&objects, object)
		append(&dependencies, dependency)
		if len(running) >= COMPILES_AT_ONCE {
			finish_oldest(&running, &built)
		}
	}
	for len(running) > 0 {
		finish_oldest(&running, &built)
	}
	if built.problem != "" {
		return
	}

	// The headers that the compiler read: the folders of the plan only, never
	// a header of a C library of the host.
	for dependency in dependencies {
		text, read_error := os.read_entire_file(dependency, context.allocator)
		if read_error != nil {
			built.problem = fmt.aprintf("cannot read %s", dependency)
			return
		}
		joined, _ := strings.replace_all(string(text), "\\\n", " ")
		for path, path_index in strings.fields(joined) {
			if path_index == 0 || path == "" {
				continue
			}
			inside := false
			for folder in plan.header_folders {
				inside ||= strings.has_prefix(path, folder)
			}
			if !inside {
				append(&built.headers_outside, strings.clone(path, result_allocator))
			}
		}
	}

	combined := fmt.aprintf("%s/combined.o", work)
	link_command := make([dynamic]string)
	append(&link_command, "ld.lld", "-r", "-o", combined)
	append(&link_command, ..objects[:])
	ok, output := run_tool(link_command[:], work)
	if !ok {
		built.problem = fmt.aprintf("ld.lld -r failed:\n%s", output)
		return
	}
	ok, output = run_tool({"llvm-nm", "-u", combined}, work)
	if !ok {
		built.problem = fmt.aprintf("llvm-nm failed:\n%s", output)
		return
	}
	built.undefined_symbols = strings.clone(strings.trim_space(output), result_allocator)

	ok, output = run_tool({"llvm-objdump", "-d", "--no-show-raw-insn", combined}, work)
	if !ok {
		built.problem = fmt.aprintf("llvm-objdump failed:\n%s", output)
		return
	}
	padding := make([dynamic]string)
	for line in strings.split_lines(output) {
		// An instruction line is "<address>: <tab><mnemonic><tab><operands>".
		parts := strings.split(line, "\t")
		if len(parts) < 2 || !strings.has_suffix(strings.trim_space(parts[0]), ":") {
			clear(&padding)
			continue
		}
		mnemonic := strings.trim_space(parts[1])
		if space := strings.index_byte(mnemonic, ' '); space >= 0 {
			mnemonic = mnemonic[:space]
		}
		if mnemonic == "" {
			continue
		}
		if mnemonic == "int3" {
			append(&padding, line)
			continue
		}
		// An int3 that an instruction follows in the same function is no padding.
		for padding_line in padding {
			append(&built.host_instruction_lines, strings.clone(padding_line, result_allocator))
		}
		clear(&padding)
		for host in HOST_INSTRUCTIONS {
			if mnemonic == host || mnemonic == strings.concatenate({host, "b"}) || mnemonic == strings.concatenate({host, "l"}) || mnemonic == strings.concatenate({host, "w"}) {
				append(&built.host_instruction_lines, strings.clone(line, result_allocator))
			}
		}
	}

	elf, read_error := os.read_entire_file(combined, context.allocator)
	if read_error != nil {
		built.problem = fmt.aprintf("cannot read %s", combined)
		return
	}
	manifest, manifest_problem := build.manifest_parse(plan.manifest_text)
	if manifest_problem != "" {
		built.problem = strings.clone(fmt.tprintf("the manifest is refused: %s", manifest_problem), result_allocator)
		return
	}
	file, converted := build.convert_elf_with_manifest(elf, manifest, nil)
	if !converted {
		built.problem = "the converter of modus refused the object"
		return
	}
	built.file = slice.clone(file, result_allocator)
	return
}

Package_Build :: struct {
	once:        sync.Once,
	which:       Package,
	source_root: string, // "" when the environment names no source.
	built:       Built_Module,
}

@(private = "file")
package_builds: [Package]Package_Build

// package_module builds the module of a package once for the whole run. It
// gives nil when the environment names no source of the package.
package_module :: proc(which: Package) -> ^Built_Module {
	entry := &package_builds[which]
	entry.which = which
	sync.once_do_with_data(&entry.once, proc(data: rawptr) {
		entry := (^Package_Build)(data)
		context.allocator = runtime.heap_allocator()
		root := environment_folder(PACKAGE_SOURCE_VARIABLES[entry.which], context.allocator)
		entry.source_root = root
		if root == "" {
			return
		}
		// The texts of the steps live in the temporary memory: the result keeps
		// a copy.
		defer free_all(context.temp_allocator)
		plan, problem := module_plan(PACKAGE_NAMES[entry.which], root)
		if problem != "" {
			entry.built.problem = strings.clone(problem)
			return
		}
		entry.built = module_build(plan, context.allocator)
		entry.built.problem = strings.clone(entry.built.problem)
	}, entry)
	if entry.source_root == "" {
		return nil
	}
	return &entry.built
}

Loaded_Module :: struct {
	file:   []u8,
	memory: []u8,
}

// package_load maps a copy of the module of a package for one test: each test
// has its own data, so tests that run at once share no state of the C part.
// A missing source is a failure: the shell of the flake names each one.
package_load :: proc(t: ^testing.T, which: Package) -> (loaded: Loaded_Module, ok: bool) {
	built := package_module(which)
	if !testing.expectf(t, built != nil, "the environment names no %s: enter the shell of the flake", PACKAGE_SOURCE_VARIABLES[which]) {
		return
	}
	if !testing.expectf(t, built.problem == "", "the build of %s failed: %s", PACKAGE_NAMES[which], built.problem) {
		return
	}
	file := built.file
	if !testing.expect_value(t, module.validate(file), module.Error.None) {
		return
	}
	head, _ := module.header(file)
	memory, error := virtual.reserve_and_commit(uint(head.memory_size))
	if !testing.expect(t, error == .None, "the host gave no memory for the module") {
		return
	}
	module.copy_segments(file, memory)
	if !testing.expect_value(t, module.rebase(file, memory, uintptr(raw_data(memory))), module.Error.None) {
		virtual.release(raw_data(memory), len(memory))
		return
	}
	for index in 1 ..< module.count(file, .Segments) {
		segment, _ := module.record(file, .Segments, index, module.Segment)
		if .Execute in segment.flags {
			testing.expect(t, virtual.protect(raw_data(memory[segment.memory_offset:]), uint(segment.memory_size), {.Read, .Execute}))
		}
	}
	return Loaded_Module{file, memory}, true
}

package_unload :: proc(loaded: Loaded_Module) {
	virtual.release(raw_data(loaded.memory), len(loaded.memory))
}

// export_of gives the address of an export, or stops the test run when the
// module has no export of that name.
export_of :: proc(loaded: Loaded_Module, name: string) -> rawptr {
	index := module.export_find(loaded.file, name)
	fmt.assertf(index != 0, "the module has no export %s", name)
	address, found := module.export_address(loaded.file, uintptr(raw_data(loaded.memory)), index)
	fmt.assertf(found, "the export %s has no address", name)
	return rawptr(address)
}

// export_number is the number of an export in its module file, from 1: the
// operation of its error record.
export_number :: proc(loaded: Loaded_Module, name: string) -> i64 {
	return i64(module.export_find(loaded.file, name))
}

// The answer of an export that can fail (Modus_Answer).
Answer :: struct {
	outcome: call_outcome.Call_Outcome,
	value:   i64,
}
#assert(size_of(Answer) == 16)

Text :: struct {
	address: rawptr,
	count:   u64,
}
#assert(size_of(Text) == 16)

text_of :: proc(value: string) -> Text {
	return {raw_data(value), u64(len(value))}
}

place_read :: proc(bytes: []u8) -> module.Table_Place {
	return {u64(uintptr(raw_data(bytes))), u64(len(bytes)), u64(len(bytes))}
}

place_append :: proc(bytes: []u8) -> module.Table_Place {
	return {u64(uintptr(raw_data(bytes))), 0, u64(len(bytes))}
}

place_of_records :: proc(records: []$T) -> module.Table_Place {
	return {u64(uintptr(raw_data(records))), 0, u64(len(records))}
}

// expect_refusal checks the outcome and the record of a call that must fail.
expect_refusal :: proc(t: ^testing.T, answer: Answer, error: errors.Error_Record, outcome: call_outcome.Call_Outcome, kind: errors.Kind, argument: i64, operation: i64, location := #caller_location) -> bool {
	ok := testing.expect_value(t, answer.outcome, outcome, location)
	ok &= testing.expect_value(t, answer.value, 0, location)
	ok &= testing.expect_value(t, errors.Kind(error.kind), kind, location)
	ok &= testing.expect_value(t, error.argument, argument, location)
	ok &= testing.expect_value(t, error.operation, operation, location)
	return ok
}

// The module of a package imports nothing, needs no symbol that its files do
// not define, reads no header of the host, and holds no instruction that
// reaches the host.
expect_freestanding :: proc(t: ^testing.T, which: Package) {
	built := package_module(which)
	if !testing.expectf(t, built != nil, "the environment names no %s", PACKAGE_SOURCE_VARIABLES[which]) {
		return
	}
	if !testing.expectf(t, built.problem == "", "the build of %s failed: %s", PACKAGE_NAMES[which], built.problem) {
		return
	}
	testing.expectf(t, built.undefined_symbols == "", "%s needs symbols that no file defines:\n%s", PACKAGE_NAMES[which], built.undefined_symbols)
	testing.expectf(t, len(built.headers_outside) == 0, "%s read headers outside its folders: %v", PACKAGE_NAMES[which], built.headers_outside)
	testing.expectf(t, len(built.host_instruction_lines) == 0, "%s holds instructions that reach the host: %v", PACKAGE_NAMES[which], built.host_instruction_lines)
	// Record 0 of a table is the empty record: a count of 1 is no import.
	testing.expect_value(t, module.count(built.file, .Imports), u32(1))
	fmt.printfln("%s: a module of %d bytes", PACKAGE_NAMES[which], len(built.file))
}
