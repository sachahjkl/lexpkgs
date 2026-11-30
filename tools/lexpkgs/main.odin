// Automation tool for the lexpkgs modular library catalog.
// Uses the Odin standard library only.
//
// Commands:
//   list                List all catalog packages in sorted order.
//   check               Validate package manifests, Lex files, zero-POSIX rules,
//                       CHANGELOG.md, changelog.d/, ROADMAP.md, and src/md/.
//   publish [package]   Print deterministic modustool build and QUIC publication
//                       commands targeting cache.modus.systems:5010.
//   test [name...]      Build each C package into a module of modus and run the
//                       tests of tests/ with real data, or only the named tests.
package lexpkgs_tool

import "core:fmt"
import "core:os"
import "core:strings"

EXIT_OK :: 0
EXIT_FAILURE :: 1
EXIT_USAGE :: 2

Command_Kind :: enum u8 {
	List    = 0,
	Check   = 1,
	Publish = 2,
	Test    = 3,
}

Command_Options :: struct {
	kind:         Command_Kind,
	package_name: string,
	cache_target: string,
	test_names:   []string,
}

DEFAULT_CACHE_ENDPOINT :: "cache.modus.systems:5010"

command_parse :: proc(args: []string) -> (options: Command_Options, problem: string) {
	options.cache_target = DEFAULT_CACHE_ENDPOINT
	if len(args) == 0 {
		return {}, "missing command; use `list`, `check`, `publish [package]`, or `test [name...]`"
	}
	switch args[0] {
	case "list":
		if len(args) != 1 {
			return {}, "`list` takes no arguments"
		}
		options.kind = .List
		return options, ""
	case "check":
		if len(args) != 1 {
			return {}, "`check` takes no arguments"
		}
		options.kind = .Check
		return options, ""
	case "test":
		options.kind = .Test
		options.test_names = args[1:]
		return options, ""
	case "publish":
		options.kind = .Publish
		index := 1
		for index < len(args) {
			arg := args[index]
			if arg == "--cache" {
				if index + 1 >= len(args) || len(args[index + 1]) == 0 {
					return {}, "`--cache` requires a host:port argument"
				}
				options.cache_target = args[index + 1]
				index += 2
				continue
			}
			if len(arg) > 0 && arg[0] == '-' {
				return {}, fmt.tprintf("unknown option `%s`", arg)
			}
			if options.package_name != "" {
				return {}, "too many arguments for `publish`; name at most one package"
			}
			options.package_name = arg
			index += 1
		}
		return options, ""
	}
	return {}, fmt.tprintf("unknown command `%s`; use `list`, `check`, `publish [package]`, or `test [name...]`", args[0])
}

run_list :: proc(root: string) -> int {
	packages, err := discover_packages(root, context.temp_allocator)
	if err != "" {
		fmt.eprintfln("lexpkgs: %s", err)
		return EXIT_FAILURE
	}
	for pkg_name in packages {
		fmt.println(pkg_name)
	}
	return EXIT_OK
}

run_check :: proc(root: string) -> int {
	problems := check_repository(root, context.temp_allocator)
	if len(problems) > 0 {
		for issue in problems {
			fmt.eprintfln("lexpkgs: check failed: %s", issue)
		}
		fmt.eprintfln("lexpkgs: %d check problem(s) found", len(problems))
		return EXIT_FAILURE
	}
	packages, _ := discover_packages(root, context.temp_allocator)
	fmt.printfln("lexpkgs: ok (%d packages verified, zero POSIX includes, project files valid)", len(packages))
	return EXIT_OK
}

run_publish :: proc(root: string, options: Command_Options) -> int {
	packages, err := discover_packages(root, context.temp_allocator)
	if err != "" {
		fmt.eprintfln("lexpkgs: %s", err)
		return EXIT_FAILURE
	}
	targets := make([dynamic]string, 0, len(packages), context.temp_allocator)
	if options.package_name != "" {
		found := false
		for name in packages {
			if name == options.package_name {
				found = true
				append(&targets, name)
				break
			}
		}
		if !found {
			fmt.eprintfln("lexpkgs: unknown package `%s`", options.package_name)
			return EXIT_USAGE
		}
	} else {
		for name in packages {
			append(&targets, name)
		}
	}

	problems := check_repository(root, context.temp_allocator)
	if len(problems) > 0 {
		for issue in problems {
			fmt.eprintfln("lexpkgs: cannot publish: %s", issue)
		}
		return EXIT_FAILURE
	}

	fmt.printfln("# lexpkgs signed publication plan for %s", options.cache_target)
	for name in targets {
		fmt.printfln("modustool module-build pkgs/%s --out build/pkgs/%s", name, name)
		fmt.printfln("# Inside modus console (configured for %s):", options.cache_target)
		fmt.printfln("#   pkg = \"%s\" |> recipes.build_project(\"build_only\")", name)
		fmt.printfln("#   pub = pkg.recipe |> recipes.publish")
		fmt.printfln("#   verified = \"%s\" |> recipes.build_project(\"verify\")", name)
	}
	return EXIT_OK
}

// The custom attributes that the source library of modus uses.
MODUS_CUSTOM_ATTRIBUTES :: "-custom-attribute:log_fact,enum_getters,member_texts,parameter_ranges,parameter_choices,parameter_instances"

// test_command gives the command that runs the tests of the C packages: the
// collections name the pinned tree of modus (MODUS_SOURCE), whose module
// reader loads each module and whose converter writes it.
test_command :: proc(root: string, modus: string, output: string, names: []string, allocator := context.temp_allocator) -> []string {
	command := make([dynamic]string, allocator)
	append(&command, "odin", "test", fmt.aprintf("%s/tests", root, allocator = allocator), "-vet")
	append(&command, fmt.aprintf("-collection:modus=%s/src/library/modus", modus, allocator = allocator))
	append(&command, fmt.aprintf("-collection:internal=%s/src/library/internal", modus, allocator = allocator))
	append(&command, fmt.aprintf("-collection:modulus=%s/src/modulus", modus, allocator = allocator))
	append(&command, fmt.aprintf("-collection:modustool=%s/tools/modustool", modus, allocator = allocator))
	append(&command, MODUS_CUSTOM_ATTRIBUTES)
	append(&command, fmt.aprintf("-out:%s", output, allocator = allocator))
	if len(names) > 0 {
		qualified := make([dynamic]string, allocator)
		for name in names {
			append(&qualified, fmt.aprintf("lexpkgs_tests.%s", name, allocator = allocator))
		}
		joined := strings.join(qualified[:], ",", allocator)
		append(&command, fmt.aprintf("-define:ODIN_TEST_NAMES=%s", joined, allocator = allocator))
	}
	return command[:]
}

run_test :: proc(root: string, options: Command_Options) -> int {
	modus := strings.trim_right(os.get_env("MODUS_SOURCE", context.temp_allocator), "/")
	if modus == "" {
		fmt.eprintln("lexpkgs: test: the environment names no MODUS_SOURCE; run `nix develop` first")
		return EXIT_USAGE
	}
	temp_base, _ := os.temp_dir(context.temp_allocator)
	if temp_base == "" {
		temp_base = "/tmp"
	}
	output := fmt.tprintf("%s/lexpkgs_packages_test_%d", strings.trim_right(temp_base, "/"), os.get_pid())
	defer os.remove(output)
	absolute_root, root_error := os.get_absolute_path(root, context.temp_allocator)
	if root_error != nil {
		fmt.eprintfln("lexpkgs: test: cannot find the folder %s: %v", root, root_error)
		return EXIT_FAILURE
	}
	command := test_command(absolute_root, modus, output, options.test_names)
	process, start_error := os.process_start({command = command, stdout = os.stdout, stderr = os.stderr})
	if start_error != nil {
		fmt.eprintfln("lexpkgs: test: cannot start odin: %v", start_error)
		return EXIT_FAILURE
	}
	state, wait_error := os.process_wait(process)
	if wait_error != nil || !state.success {
		return EXIT_FAILURE
	}
	return EXIT_OK
}

main :: proc() {
	options, problem := command_parse(os.args[1:])
	if problem != "" {
		fmt.eprintfln("lexpkgs: %s", problem)
		os.exit(EXIT_USAGE)
	}
	code: int
	switch options.kind {
	case .List:
		code = run_list(".")
	case .Check:
		code = run_check(".")
	case .Publish:
		code = run_publish(".", options)
	case .Test:
		code = run_test(".", options)
	}
	os.exit(code)
}
