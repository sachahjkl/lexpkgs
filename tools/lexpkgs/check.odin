// Catalog, zero-POSIX, changelog, roadmap, and intent checks for lexpkgs.
package lexpkgs_tool

import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"

// Format property: changelog fragment subjects hold at most 48 bytes.
CHANGELOG_SUBJECT_LIMIT :: 48

// Format property: Keep a Changelog 1.1.0 valid entry categories.
Changelog_Entry_Type :: enum u8 {
	Added      = 0,
	Changed    = 1,
	Deprecated = 2,
	Removed    = 3,
	Fixed      = 4,
	Security   = 5,
}

@(rodata)
CHANGELOG_TYPE_NAMES := [Changelog_Entry_Type]string {
	.Added      = "Added",
	.Changed    = "Changed",
	.Deprecated = "Deprecated",
	.Removed    = "Removed",
	.Fixed      = "Fixed",
	.Security   = "Security",
}

// Closed list of forbidden POSIX header names or prefixes under pkgs/.
@(rodata)
FORBIDDEN_POSIX_HEADERS := [?]string {
	"unistd.h",
	"fcntl.h",
	"pthread.h",
	"sys/",
	"stdio.h",
	"dirent.h",
	"dlfcn.h",
	"signal.h",
	"termios.h",
	"netdb.h",
	"arpa/",
	"netinet/",
	"poll.h",
	"epoll.h",
}

// Required files inside every package directory under pkgs/. A C package
// also has <name>.recipe, <name>.manifest and <name>_entry.c; an Odin package
// has module.txt (src/md/c_packages.md).
@(rodata)
REQUIRED_PACKAGE_FILES := [2]string {
	"project.lex",
	"pins.lex",
}

// The keys of a recipe (src/md/c_packages.md, "The form of a C package").
Recipe_Key :: enum u8 {
	Recipe,
	Version,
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

@(rodata)
RECIPE_KEY_WORDS := [Recipe_Key]string {
	.Recipe        = "recipe",
	.Version       = "version",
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

// The keys that a recipe holds exactly once.
@(rodata)
RECIPE_SINGLE_KEYS := [?]Recipe_Key{.Recipe, .Version, .Source, .Source_Hash, .Unpack, .Root, .Runtime, .Manifest}

// Format property: an SRI SHA-256 hash is "sha256-" and 44 characters of base64.
SOURCE_HASH_LENGTH :: 51

// What one recipe pins: the archive and its hash.
Recipe_Pin :: struct {
	source:      string,
	source_hash: string,
}

// Required headings in ROADMAP.md in exact order.
@(rodata)
REQUIRED_ROADMAP_HEADINGS := [4]string {
	"# Roadmap",
	"## Now",
	"## Next",
	"## Later",
}

// join_path concatenates path segments with '/'.
join_path :: proc(parts: ..string, allocator := context.temp_allocator) -> string {
	return strings.join(parts, "/", allocator)
}

// discover_packages returns all sorted package folder names under <root>/pkgs.
discover_packages :: proc(root: string, allocator := context.allocator) -> (names: []string, err_msg: string) {
	pkgs_dir := join_path(root, "pkgs")
	handle, open_err := os.open(pkgs_dir)
	if open_err != nil {
		return nil, fmt.tprintf("cannot open %s: %v", pkgs_dir, open_err)
	}
	defer os.close(handle)

	infos, read_err := os.read_dir(handle, -1, context.temp_allocator)
	if read_err != nil {
		return nil, fmt.tprintf("cannot list %s: %v", pkgs_dir, read_err)
	}

	found := make([dynamic]string, 0, len(infos), allocator)
	for info in infos {
		if info.type != .Directory || len(info.name) == 0 || info.name[0] == '.' {
			continue
		}
		append(&found, strings.clone(info.name, allocator))
	}
	slice.sort(found[:])
	return found[:], ""
}

// source_find_forbidden_posix_include scans C/C++ preprocessor #include lines
// and returns the first forbidden POSIX header found alongside its 1-based line number.
source_find_forbidden_posix_include :: proc(source: string) -> (header: string, line_number: int, forbidden: bool) {
	line_index := 0
	remaining := source
	for raw_line in strings.split_lines_iterator(&remaining) {
		line_index += 1
		trimmed := strings.trim_space(raw_line)
		if !strings.has_prefix(trimmed, "#") {
			continue
		}
		after_hash := strings.trim_space(trimmed[1:])
		if !strings.has_prefix(after_hash, "include") {
			continue
		}
		rest := strings.trim_space(after_hash[len("include"):])
		if len(rest) < 3 {
			continue
		}
		close_ch: u8
		if rest[0] == '<' {
			close_ch = '>'
		} else if rest[0] == '"' {
			close_ch = '"'
		} else {
			continue
		}
		end_idx := strings.index_byte(rest[1:], close_ch)
		if end_idx <= 0 {
			continue
		}
		inc := strings.trim_space(rest[1 : 1 + end_idx])
		for banned in FORBIDDEN_POSIX_HEADERS {
			if strings.has_suffix(banned, "/") {
				if strings.has_prefix(inc, banned) {
					return inc, line_index, true
				}
			} else if inc == banned {
				return inc, line_index, true
			}
		}
	}
	return "", 0, false
}

// odin_source_find_host_core_import forbids `import "core:..."` in freestanding
// Odin sources under pkgs/ unless the file starts with `#+build !freestanding`.
odin_source_find_host_core_import :: proc(source: string) -> (line_number: int, forbidden: bool) {
	if strings.has_prefix(source, "#+build !freestanding") {
		return 0, false
	}
	line_index := 0
	remaining := source
	for raw_line in strings.split_lines_iterator(&remaining) {
		line_index += 1
		trimmed := strings.trim_space(raw_line)
		if strings.has_prefix(trimmed, "import ") && strings.contains(trimmed, "\"core:") {
			return line_index, true
		}
	}
	return 0, false
}

// module_txt_check verifies that module.txt declares `name: <pkg_name>` and `library: yes|no`.
module_txt_check :: proc(content: string, expected_name: string) -> string {
	found_name := false
	found_library := false
	remaining := content
	for raw_line in strings.split_lines_iterator(&remaining) {
		trimmed := strings.trim_space(raw_line)
		if trimmed == "" || strings.has_prefix(trimmed, "#") {
			continue
		}
		if strings.has_prefix(trimmed, "name:") {
			actual := strings.trim_space(trimmed[len("name:"):])
			if actual != expected_name {
				return fmt.tprintf("module.txt declares name `%s`, expected `%s`", actual, expected_name)
			}
			found_name = true
		} else if strings.has_prefix(trimmed, "library:") {
			val := strings.trim_space(trimmed[len("library:"):])
			if val != "yes" && val != "no" {
				return fmt.tprintf("module.txt library must be `yes` or `no`, found `%s`", val)
			}
			found_library = true
		}
	}
	if !found_name {
		return "module.txt is missing `name: <package>`"
	}
	if !found_library {
		return "module.txt is missing `library: yes|no`"
	}
	return ""
}

// recipe_check validates the recipe of the package name: each key known, each
// single key once, the name of the recipe, the hash form, the unpack form,
// the runtime, and each file of the package that the recipe names. Paths of
// patch, adapter, manifest, include and force_include are relative to the
// folder of the package. It gives the pin of the recipe for the check that
// one archive has one hash.
recipe_check :: proc(content: string, name: string, package_dir: string) -> (pin: Recipe_Pin, problem: string) {
	seen: [Recipe_Key]int
	remaining := content
	line_number := 0
	for raw_line in strings.split_lines_iterator(&remaining) {
		line_number += 1
		trimmed := strings.trim_space(raw_line)
		if trimmed == "" || strings.has_prefix(trimmed, "#") {
			continue
		}
		colon := strings.index(trimmed, ": ")
		if colon <= 0 {
			return {}, fmt.tprintf("line %d has no `key: value` form", line_number)
		}
		word := trimmed[:colon]
		value := strings.trim_space(trimmed[colon + 2:])
		key: Recipe_Key
		known := false
		for candidate in Recipe_Key {
			if RECIPE_KEY_WORDS[candidate] == word {
				key = candidate
				known = true
			}
		}
		if !known {
			return {}, fmt.tprintf("line %d has the unknown key `%s`", line_number, word)
		}
		if value == "" {
			return {}, fmt.tprintf("line %d has no value", line_number)
		}
		seen[key] += 1
		switch key {
		case .Recipe:
			if value != name {
				return {}, fmt.tprintf("the recipe is `%s`, expected `%s`", value, name)
			}
		case .Source:
			pin.source = value
		case .Source_Hash:
			if len(value) != SOURCE_HASH_LENGTH || !strings.has_prefix(value, "sha256-") {
				return {}, fmt.tprintf("the source hash `%s` is not `sha256-` and 44 characters of base64", value)
			}
			pin.source_hash = value
		case .Unpack:
			if value != "tar.gz" && value != "zip" {
				return {}, fmt.tprintf("unpack must be `tar.gz` or `zip`, found `%s`", value)
			}
		case .Runtime:
			if value != "thin_libc" {
				return {}, fmt.tprintf("the runtime must be `thin_libc`, found `%s`", value)
			}
		case .Manifest:
			if value != fmt.tprintf("%s.manifest", name) {
				return {}, fmt.tprintf("the manifest must be `%s.manifest`, found `%s`", name, value)
			}
			fallthrough
		case .Patch, .Adapter, .Force_Include, .Include:
			if strings.contains(value, "..") || strings.has_prefix(value, "/") {
				return {}, fmt.tprintf("line %d names `%s` outside the folder of the package", line_number, value)
			}
			if !os.exists(join_path(package_dir, value)) {
				return {}, fmt.tprintf("line %d names `%s`, which the package does not have", line_number, value)
			}
		case .Version, .Root, .Compile, .Define, .Flag, .Test:
		}
	}
	for key in RECIPE_SINGLE_KEYS {
		if seen[key] != 1 {
			return {}, fmt.tprintf("the key `%s` must appear once, found %d", RECIPE_KEY_WORDS[key], seen[key])
		}
	}
	return pin, ""
}

// manifest_module_check verifies that a manifest describes the module name.
manifest_module_check :: proc(content: string, name: string) -> string {
	remaining := content
	for raw_line in strings.split_lines_iterator(&remaining) {
		trimmed := strings.trim_space(raw_line)
		if strings.has_prefix(trimmed, "module:") {
			actual := strings.trim_space(trimmed[len("module:"):])
			if actual != name {
				return fmt.tprintf("the manifest describes the module `%s`, expected `%s`", actual, name)
			}
			return ""
		}
	}
	return "the manifest has no `module:` line"
}

// lex_pins_check refuses a hash in a Lex file: the recipe is the only place
// of the hash of an upstream source.
lex_pins_check :: proc(content: string) -> string {
	if strings.contains(content, "sha256-") {
		return "holds a source hash; the recipe is its only place"
	}
	return ""
}

// changelog_type_valid reports whether text matches one Keep a Changelog 1.1.0 category.
changelog_type_valid :: proc(text: string) -> bool {
	for valid in CHANGELOG_TYPE_NAMES {
		if text == valid {
			return true
		}
	}
	return false
}

// changelog_fragment_name_check validates `<yyyymmdd-hhmmss>-<subject>.md`.
changelog_fragment_name_check :: proc(name: string) -> string {
	if !strings.has_suffix(name, ".md") {
		return "fragment file name must end with `.md`"
	}
	stem := name[:len(name) - 3]
	if len(stem) < 17 || stem[8] != '-' || stem[15] != '-' {
		return "fragment file name must match `<yyyymmdd-hhmmss>-<subject>.md`"
	}
	for index in 0 ..< 15 {
		if index == 8 {
			continue
		}
		ch := stem[index]
		if ch < '0' || ch > '9' {
			return "fragment timestamp must contain only ASCII digits"
		}
	}
	subject := stem[16:]
	if len(subject) == 0 || len(subject) > CHANGELOG_SUBJECT_LIMIT {
		return "fragment subject must be 1 to 48 bytes"
	}
	for index in 0 ..< len(subject) {
		ch := subject[index]
		is_lower := ch >= 'a' && ch <= 'z'
		is_digit := ch >= '0' && ch <= '9'
		if !is_lower && !is_digit && ch != '-' {
			return "fragment subject must contain only lowercase letters, digits, and `-`"
		}
	}
	return ""
}

// changelog_fragment_content_check validates `type: <type>`, blank line 2, and entry text.
changelog_fragment_content_check :: proc(content: string) -> string {
	lines := strings.split_lines(content, context.temp_allocator)
	if len(lines) < 3 {
		return "fragment must contain at least 3 lines (`type: <type>`, blank line, entry)"
	}
	if !strings.has_prefix(lines[0], "type: ") {
		return "line 1 must start with `type: `"
	}
	kind_text := lines[0][len("type: "):]
	if !changelog_type_valid(kind_text) {
		return fmt.tprintf("unknown changelog type `%s`", kind_text)
	}
	if lines[1] != "" {
		return "line 2 must be empty"
	}
	entry := strings.trim_space(lines[2])
	if len(entry) == 0 {
		return "line 3 must hold the entry summary"
	}
	return ""
}

// roadmap_content_check verifies `# Roadmap`, `## Now`, `## Next`, `## Later` in order.
roadmap_content_check :: proc(content: string) -> string {
	next_required := 0
	remaining := content
	for raw_line in strings.split_lines_iterator(&remaining) {
		trimmed := strings.trim_space(raw_line)
		if next_required < len(REQUIRED_ROADMAP_HEADINGS) && trimmed == REQUIRED_ROADMAP_HEADINGS[next_required] {
			next_required += 1
		}
	}
	if next_required < len(REQUIRED_ROADMAP_HEADINGS) {
		return fmt.tprintf("ROADMAP.md is missing required heading `%s` in canonical order", REQUIRED_ROADMAP_HEADINGS[next_required])
	}
	return ""
}

// intent_index_check verifies src/md/README.md lists every other Markdown file under src/md/.
intent_index_check :: proc(root: string, problems: ^[dynamic]string, allocator := context.temp_allocator) {
	md_dir := join_path(root, "src/md")
	readme_path := join_path(md_dir, "README.md")
	readme_bytes, readme_err := os.read_entire_file(readme_path, context.temp_allocator)
	if readme_err != nil {
		append(problems, fmt.aprintf("cannot read %s: %v", readme_path, readme_err, allocator = allocator))
		return
	}
	readme := string(readme_bytes)
	if !strings.contains(readme, "## File Index") {
		append(problems, fmt.aprintf("%s is missing `## File Index`", readme_path, allocator = allocator))
	}

	handle, open_err := os.open(md_dir)
	if open_err != nil {
		append(problems, fmt.aprintf("cannot open %s: %v", md_dir, open_err, allocator = allocator))
		return
	}
	defer os.close(handle)
	infos, read_err := os.read_dir(handle, -1, context.temp_allocator)
	if read_err != nil {
		append(problems, fmt.aprintf("cannot list %s: %v", md_dir, read_err, allocator = allocator))
		return
	}
	for info in infos {
		if info.type != .Regular || !strings.has_suffix(info.name, ".md") || info.name == "README.md" {
			continue
		}
		needle := fmt.tprintf("(%s)", info.name)
		if !strings.contains(readme, needle) {
			append(problems, fmt.aprintf("%s does not index `%s`", readme_path, info.name, allocator = allocator))
		}
	}
}

@(private = "file")
check_package_tree :: proc(pkg_dir: string, problems: ^[dynamic]string, allocator := context.temp_allocator) {
	handle, open_err := os.open(pkg_dir)
	if open_err != nil {
		append(problems, fmt.aprintf("cannot open %s: %v", pkg_dir, open_err, allocator = allocator))
		return
	}
	defer os.close(handle)
	infos, read_err := os.read_dir(handle, -1, context.temp_allocator)
	if read_err != nil {
		append(problems, fmt.aprintf("cannot list %s: %v", pkg_dir, read_err, allocator = allocator))
		return
	}
	for info in infos {
		if len(info.name) == 0 || info.name[0] == '.' {
			continue
		}
		full_path := join_path(pkg_dir, info.name)
		if info.type == .Directory {
			check_package_tree(full_path, problems, allocator)
			continue
		}
		if info.type != .Regular {
			continue
		}
		is_c_file := strings.has_suffix(info.name, ".c") || strings.has_suffix(info.name, ".h")
		is_odin_file := strings.has_suffix(info.name, ".odin")
		if !is_c_file && !is_odin_file {
			continue
		}
		bytes, file_err := os.read_entire_file(full_path, context.temp_allocator)
		if file_err != nil {
			append(problems, fmt.aprintf("cannot read %s: %v", full_path, file_err, allocator = allocator))
			continue
		}
		text := string(bytes)
		if is_c_file {
			if header, line_no, banned := source_find_forbidden_posix_include(text); banned {
				append(problems, fmt.aprintf("%s:%d includes forbidden POSIX header `%s`", full_path, line_no, header, allocator = allocator))
			}
		} else if is_odin_file {
			if line_no, banned := odin_source_find_host_core_import(text); banned {
				append(problems, fmt.aprintf("%s:%d imports host `core:*` in freestanding package", full_path, line_no, allocator = allocator))
			}
		}
	}
}

// check_c_package validates the files of a C package: its recipe, its
// manifest, its entry, and no module.txt. pins maps each archive to the hash
// that the first recipe of that archive gives.
@(private = "file")
check_c_package :: proc(name: string, package_dir: string, recipe: string, pins: ^map[string]string, problems: ^[dynamic]string, allocator := context.temp_allocator) {
	pin, issue := recipe_check(recipe, name, package_dir)
	if issue != "" {
		append(problems, fmt.aprintf("pkgs/%s/%s.recipe: %s", name, name, issue, allocator = allocator))
		return
	}
	if known, found := pins[pin.source]; found && known != pin.source_hash {
		append(problems, fmt.aprintf("pkgs/%s/%s.recipe pins %s with %s; another recipe pins it with %s", name, name, pin.source, pin.source_hash, known, allocator = allocator))
	} else if !found {
		pins[pin.source] = pin.source_hash
	}
	manifest_path := join_path(package_dir, fmt.tprintf("%s.manifest", name))
	if manifest_bytes, manifest_err := os.read_entire_file(manifest_path, context.temp_allocator); manifest_err == nil {
		if manifest_issue := manifest_module_check(string(manifest_bytes), name); manifest_issue != "" {
			append(problems, fmt.aprintf("pkgs/%s/%s.manifest: %s", name, name, manifest_issue, allocator = allocator))
		}
	}
	if !os.exists(join_path(package_dir, fmt.tprintf("%s_entry.c", name))) {
		append(problems, fmt.aprintf("pkgs/%s has no `%s_entry.c`", name, name, allocator = allocator))
	}
	if os.exists(join_path(package_dir, "module.txt")) {
		append(problems, fmt.aprintf("pkgs/%s is a C package: its recipe and its manifest replace `module.txt`", name, allocator = allocator))
	}
}

// check_repository validates top-level files, every package under pkgs/,
// zero-POSIX source compliance, changelog.d/, ROADMAP.md, and src/md/.
check_repository :: proc(root: string, allocator := context.temp_allocator) -> []string {
	problems := make([dynamic]string, 0, 16, allocator)

	required_root_files := [?]string{
		"README.md",
		"CHANGELOG.md",
		"ROADMAP.md",
		"AGENTS.md",
		"flake.nix",
		"project.lex",
		"pins.lex",
		"changelog.d/README.md",
		"src/md/README.md",
	}
	for rel in required_root_files {
		full := join_path(root, rel)
		if !os.exists(full) {
			append(&problems, fmt.aprintf("missing required file `%s`", rel, allocator = allocator))
		}
	}

	// Verify top-level project.lex and pins.lex reference every discovered package.
	root_project_bytes, proj_err := os.read_entire_file(join_path(root, "project.lex"), context.temp_allocator)
	root_pins_bytes, pins_err := os.read_entire_file(join_path(root, "pins.lex"), context.temp_allocator)
	root_project := proj_err == nil ? string(root_project_bytes) : ""
	root_pins := pins_err == nil ? string(root_pins_bytes) : ""

	if issue := lex_pins_check(root_pins); issue != "" {
		append(&problems, fmt.aprintf("pins.lex %s", issue, allocator = allocator))
	}
	// The shared glue of the C packages follows the zero-POSIX rule too.
	if os.exists(join_path(root, "glue")) {
		check_package_tree(join_path(root, "glue"), &problems, allocator)
	}
	pins := make(map[string]string, context.temp_allocator)

	packages, pkg_err := discover_packages(root, context.temp_allocator)
	if pkg_err != "" {
		append(&problems, strings.clone(pkg_err, allocator))
	} else if len(packages) == 0 {
		append(&problems, strings.clone("pkgs/ contains no package directories", allocator))
	} else {
		for pkg_name in packages {
			if root_project != "" && !strings.contains(root_project, pkg_name) {
				append(&problems, fmt.aprintf("project.lex does not export package `%s`", pkg_name, allocator = allocator))
			}
			if root_pins != "" && !strings.contains(root_pins, pkg_name) {
				append(&problems, fmt.aprintf("pins.lex does not pin package `%s`", pkg_name, allocator = allocator))
			}
			pkg_dir := join_path(root, "pkgs", pkg_name)
			for req in REQUIRED_PACKAGE_FILES {
				req_path := join_path(pkg_dir, req)
				if !os.exists(req_path) {
					append(&problems, fmt.aprintf("pkgs/%s is missing `%s`", pkg_name, req, allocator = allocator))
				}
			}
			if pins_bytes, pins_package_err := os.read_entire_file(join_path(pkg_dir, "pins.lex"), context.temp_allocator); pins_package_err == nil {
				if issue := lex_pins_check(string(pins_bytes)); issue != "" {
					append(&problems, fmt.aprintf("pkgs/%s/pins.lex %s", pkg_name, issue, allocator = allocator))
				}
			}
			recipe_path := join_path(pkg_dir, fmt.tprintf("%s.recipe", pkg_name))
			if recipe_bytes, recipe_err := os.read_entire_file(recipe_path, context.temp_allocator); recipe_err == nil {
				check_c_package(pkg_name, pkg_dir, string(recipe_bytes), &pins, &problems, allocator)
			} else {
				mod_txt_path := join_path(pkg_dir, "module.txt")
				if mod_bytes, mod_err := os.read_entire_file(mod_txt_path, context.temp_allocator); mod_err == nil {
					if issue := module_txt_check(string(mod_bytes), pkg_name); issue != "" {
						append(&problems, fmt.aprintf("pkgs/%s: %s", pkg_name, issue, allocator = allocator))
					}
				} else {
					append(&problems, fmt.aprintf("pkgs/%s has no `%s.recipe` and no `module.txt`", pkg_name, pkg_name, allocator = allocator))
				}
			}
			check_package_tree(pkg_dir, &problems, allocator)
		}
	}

	// Check ROADMAP.md structure.
	if roadmap_bytes, rm_err := os.read_entire_file(join_path(root, "ROADMAP.md"), context.temp_allocator); rm_err == nil {
		if issue := roadmap_content_check(string(roadmap_bytes)); issue != "" {
			append(&problems, strings.clone(issue, allocator))
		}
	}

	// Check changelog.d/ fragments.
	cl_dir := join_path(root, "changelog.d")
	if cl_handle, cl_err := os.open(cl_dir); cl_err == nil {
		defer os.close(cl_handle)
		if cl_infos, list_err := os.read_dir(cl_handle, -1, context.temp_allocator); list_err == nil {
			for info in cl_infos {
				if info.type != .Regular || info.name == "README.md" {
					continue
				}
				if name_issue := changelog_fragment_name_check(info.name); name_issue != "" {
					append(&problems, fmt.aprintf("changelog.d/%s: %s", info.name, name_issue, allocator = allocator))
				}
				frag_path := join_path(cl_dir, info.name)
				if frag_bytes, f_err := os.read_entire_file(frag_path, context.temp_allocator); f_err == nil {
					if content_issue := changelog_fragment_content_check(string(frag_bytes)); content_issue != "" {
						append(&problems, fmt.aprintf("changelog.d/%s: %s", info.name, content_issue, allocator = allocator))
					}
				}
			}
		}
	}

	// Check src/md/ file index.
	intent_index_check(root, &problems, allocator)

	return problems[:]
}
