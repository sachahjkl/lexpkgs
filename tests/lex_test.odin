#+build !freestanding
// The check of the Lex declarations of lexpkgs (the root project.lex and the
// project.lex of each package, with their pins.lex): each file evaluates with
// the declaration evaluator of the pinned modus, and the projects service of
// modus loads the evaluation and the pins. "lexpkgs check" runs this test.
package lexpkgs_tests

import "core:fmt"
import "core:mem"
import "core:os"
import "core:testing"
import "internal:projects/projects_core"
import "modus:contract/blake3"
import pr "modus:contract/plans_recipes"
import "modus:contract/release"
import "modus:lex_evaluator"
import build "modustool:build"

// Inline capacity: the bytes of one evaluated project of lexpkgs.
LEX_EVALUATION_BYTES :: 16 * 1024

// lex_catalog gives the catalog declaration that modus binds to "catalog":
// the generator of the pinned modus writes it from a boot image. The module
// bytes are names only: the check proves the form of each declaration, and a
// recipe hash of this check is no hash of a real build.
lex_catalog :: proc() -> (catalog: string, problem: string) {
	names := [?]string{build.ROOT_SERVICE_MODULE, "console", build.CATALOG_C_BUILDER_MODULE, build.CATALOG_C_COMPILER_MODULE, build.CATALOG_ASSEMBLER_MODULE, build.CATALOG_HOST_MODULE}
	files := make([]build.Image_File, len(names), context.temp_allocator)
	for name, index in names {
		files[index] = {name = name, file = transmute([]u8)fmt.tprintf("%s-module", name)}
	}
	image := build.boot_image_encode(files, len(files))
	return build.system_catalog_of_image(image, release.RELEASE_NUMBER, .Boot_Image)
}

lex_workspace :: proc() -> ^lex_evaluator.Declaration_Workspace {
	workspace := new(lex_evaluator.Declaration_Workspace, context.temp_allocator)
	pools := lex_evaluator.declaration_pools_of_scale(0)
	memory, _ := mem.alloc_bytes(lex_evaluator.declaration_workspace_bytes(pools), 64, context.temp_allocator)
	lex_evaluator.declaration_workspace_carve(workspace, memory, pools)
	return workspace
}

// lex_project_problem evaluates a project.lex, loads it with its pins.lex as
// the projects service of modus does, and evaluates each output that outputs
// names into a recipe. It gives "" when each step passes.
lex_project_problem :: proc(project: string, pins: []u8, name: string, catalog: string, outputs: []string) -> string {
	bindings := [1]lex_evaluator.Declaration_Binding{{name = "catalog", kind = .Lex_Source, source = catalog}}
	// here() is a tree hash; any hash gives the same form of the declaration.
	config := lex_evaluator.Declaration_Config{bindings = bindings[:], has_here = true, here_hash = blake3.hash(transmute([]u8)name), stack_bytes = 2 * 1024 * 1024}
	workspace := lex_workspace()
	result := lex_evaluator.declaration_evaluate(workspace, project, "", config)
	if !result.ok {
		return fmt.tprintf("project.lex does not evaluate: %v at line %d column %d: %s", result.failure_kind, result.line, result.column, result.detail)
	}
	evaluation: [LEX_EVALUATION_BYTES]u8
	length, evaluated := lex_evaluator.declaration_evaluate_to_buffer(workspace, project, "", config, evaluation[:])
	if !evaluated {
		return fmt.tprintf("the evaluation of project.lex does not fit %d bytes", LEX_EVALUATION_BYTES)
	}
	state := new(projects_core.Projects_State, context.temp_allocator)
	table := new(projects_core.Loaded_Projects, context.temp_allocator)
	store := new(pr.Memory_Private_Store, context.temp_allocator)
	projects_core.state_init(state)
	projects_core.loaded_projects_init(table, pr.memory_private_store_port(store))
	if _, refusal := projects_core.load_project(table, state, 1, transmute([]u8)name, evaluation[:length], pins); refusal != .None {
		return fmt.tprintf("the projects service of modus refuses the project and its pins: %v", refusal)
	}
	for output in outputs {
		output_result := lex_evaluator.declaration_evaluate(workspace, project, fmt.tprintf("outputs.%s", output), config)
		if !output_result.ok || output_result.value.kind != .Recipe_Ref {
			return fmt.tprintf("outputs.%s is not a recipe: %v %s", output, output_result.failure_kind, output_result.detail)
		}
	}
	return ""
}

@(test)
lex_declarations_evaluate :: proc(t: ^testing.T) {
	catalog, catalog_problem := lex_catalog()
	if !testing.expectf(t, catalog_problem == "", "the catalog generator of modus refused: %s", catalog_problem) {
		return
	}
	root := repository_folder()
	packages := [?]string{"modus_sdk", "stb_image", "stb_image_write", "stb_truetype", "stb_vorbis", "miniaudio", "sqlite", "lua", "zstd"}
	outputs := make([dynamic]string, context.temp_allocator)
	append(&outputs, "default")
	append(&outputs, ..packages[:])
	check :: proc(t: ^testing.T, folder, name, catalog: string, outputs: []string) {
		project, project_error := os.read_entire_file(fmt.tprintf("%s/project.lex", folder), context.temp_allocator)
		pins, pins_error := os.read_entire_file(fmt.tprintf("%s/pins.lex", folder), context.temp_allocator)
		if !testing.expectf(t, project_error == nil && pins_error == nil, "%s: cannot read project.lex or pins.lex", folder) {
			return
		}
		problem := lex_project_problem(string(project), pins, name, catalog, outputs)
		testing.expectf(t, problem == "", "%s: %s", folder, problem)
	}
	check(t, root, "lexpkgs", catalog, outputs[:])
	for name in packages {
		check(t, fmt.tprintf("%s/pkgs/%s", root, name), name, catalog, {"default"})
	}
}

// The check refuses the faults that it exists for.
@(test)
lex_declarations_refuse_wrong_files :: proc(t: ^testing.T) {
	catalog, catalog_problem := lex_catalog()
	if !testing.expectf(t, catalog_problem == "", "the catalog generator of modus refused: %s", catalog_problem) {
		return
	}
	good :: "let base = { source = here(), target = \"demo\" } in project { source = here(), outputs = { default = recipe(catalog.modules.host, base) }, development = { modules = [catalog.modules.host], stores = [store(\"demo\", .Read)] } }"
	empty_pins := transmute([]u8)string("{}")
	testing.expect_value(t, lex_project_problem(good, empty_pins, "demo", catalog, {"default"}), "")
	Case :: struct {
		why, project, pins: string,
	}
	cases := [?]Case {
		{"with adds a field", "let base = { source = here() } in project { source = here(), outputs = { default = recipe(catalog.modules.host, base with { target = \"demo\" }) } }", "{}"},
		{"a store right in lower case", "project { source = here(), outputs = { default = recipe(catalog.modules.host, { source = here() }) }, development = { modules = [catalog.modules.host], stores = [store(\"demo\", .read)] } }", "{}"},
		{"a pins file that is not pins", good, "{ license = \"MIT\" }"},
		{"a name that the catalog does not have", "project { source = here(), outputs = { default = recipe(catalog.modules.nothing, { source = here() }) } }", "{}"},
		{"no project", "{ source = here() }", "{}"},
		{"the field console, which modus renamed development", "project { source = here(), outputs = { default = recipe(catalog.modules.host, { source = here() }) }, console = { modules = [catalog.modules.host], stores = [store(\"demo\", .Read)] } }", "{}"},
	}
	for item in cases {
		problem := lex_project_problem(item.project, transmute([]u8)item.pins, "demo", catalog, {"default"})
		testing.expectf(t, problem != "", "%s must be refused", item.why)
	}
}
