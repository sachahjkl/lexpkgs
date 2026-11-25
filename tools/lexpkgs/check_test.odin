// Unit tests for tools/lexpkgs CLI parsing, zero-POSIX header enforcement,
// module.txt validation, changelog/roadmap/intent checks, and full catalog check.
package lexpkgs_tool

import "core:strings"
import "core:testing"

@(test)
command_parse_accepts_valid_and_refuses_invalid_inputs :: proc(t: ^testing.T) {
	defer free_all(context.temp_allocator)

	// Refusals first: empty, unknown command, stray args, missing --cache value.
	_, err := command_parse(nil)
	testing.expect(t, err != "", "empty args must be refused")

	_, err = command_parse({"unknown"})
	testing.expect(t, err != "", "unknown command must be refused")

	_, err = command_parse({"list", "extra"})
	testing.expect(t, err != "", "list with extra argument must be refused")

	_, err = command_parse({"check", "extra"})
	testing.expect(t, err != "", "check with extra argument must be refused")

	_, err = command_parse({"publish", "--cache"})
	testing.expect(t, err != "", "publish --cache without value must be refused")

	_, err = command_parse({"publish", "--bogus"})
	testing.expect(t, err != "", "publish with unknown flag must be refused")

	_, err = command_parse({"publish", "sqlite", "lua"})
	testing.expect(t, err != "", "publish with two packages must be refused")

	// Valid commands.
	opts, ok_err := command_parse({"list"})
	testing.expect_value(t, ok_err, "")
	testing.expect_value(t, opts.kind, Command_Kind.List)

	opts, ok_err = command_parse({"check"})
	testing.expect_value(t, ok_err, "")
	testing.expect_value(t, opts.kind, Command_Kind.Check)

	opts, ok_err = command_parse({"publish", "sqlite", "--cache", "127.0.0.1:5010"})
	testing.expect_value(t, ok_err, "")
	testing.expect_value(t, opts.kind, Command_Kind.Publish)
	testing.expect_value(t, opts.package_name, "sqlite")
	testing.expect_value(t, opts.cache_target, "127.0.0.1:5010")
}

@(test)
posix_include_scanner_refuses_every_banned_header_and_allows_freestanding :: proc(t: ^testing.T) {
	defer free_all(context.temp_allocator)

	bad_samples := [?]string{
		"#include <unistd.h>\n",
		"  #  include <fcntl.h>\n",
		"#include <pthread.h>\n",
		"#include <sys/stat.h>\n",
		"#include <sys/mman.h>\n",
		"#include <stdio.h>\n",
		"#include \"dirent.h\"\n",
		"#include <dlfcn.h>\n",
		"#include <netinet/in.h>\n",
		"#include <arpa/inet.h>\n",
		"#include <poll.h>\n",
	}
	for sample in bad_samples {
		header, line_no, banned := source_find_forbidden_posix_include(sample)
		testing.expectf(t, banned && line_no == 1 && len(header) > 0, "must refuse POSIX include: %q", sample)
	}

	clean := `
// Freestanding headers only.
#include <stddef.h>
#include <stdint.h>
#include "modus_sqlite_contract.h"
`
	_, _, banned := source_find_forbidden_posix_include(clean)
	testing.expect(t, !banned, "freestanding headers must be accepted")
}

@(test)
odin_freestanding_import_guard_refuses_core_imports :: proc(t: ^testing.T) {
	bad := "package demo\nimport \"core:os\"\n"
	line_no, banned := odin_source_find_host_core_import(bad)
	testing.expect(t, banned && line_no == 2, "must refuse core:os import in freestanding package")

	host_test := "#+build !freestanding\npackage demo\nimport \"core:testing\"\n"
	_, test_banned := odin_source_find_host_core_import(host_test)
	testing.expect(t, !test_banned, "host-only test file may import core:testing")

	clean := "package modus_sdk\nSdk_Status :: enum u8 { Ok = 0 }\n"
	_, clean_banned := odin_source_find_host_core_import(clean)
	testing.expect(t, !clean_banned, "freestanding package without core imports must pass")
}

@(test)
module_txt_changelog_and_roadmap_validators_catch_edges :: proc(t: ^testing.T) {
	defer free_all(context.temp_allocator)

	testing.expect(t, module_txt_check("", "sqlite") != "", "empty module.txt must fail")
	testing.expect(t, module_txt_check("name: other\nlibrary: no\n", "sqlite") != "", "mismatched name must fail")
	testing.expect(t, module_txt_check("name: sqlite\nlibrary: maybe\n", "sqlite") != "", "invalid library value must fail")
	testing.expect_value(t, module_txt_check("name: sqlite\nlibrary: no\n", "sqlite"), "")

	testing.expect(t, changelog_fragment_name_check("bad.md") != "", "short name must fail")
	testing.expect(t, changelog_fragment_name_check("20261125-223500-UPPER.md") != "", "uppercase subject must fail")
	long_frag := strings.concatenate({"20261125-223500-", strings.repeat("a", 49, context.temp_allocator), ".md"}, context.temp_allocator)
	testing.expect(t, changelog_fragment_name_check(long_frag) != "", "49-byte subject must fail")
	testing.expect_value(t, changelog_fragment_name_check("20261125-223500-initial-catalog.md"), "")

	testing.expect(t, changelog_fragment_content_check("type: Unknown\n\n**X.** Y.\n") != "", "unknown type must fail")
	testing.expect(t, changelog_fragment_content_check("type: Added\nnot blank\n**X.** Y.\n") != "", "non-blank line 2 must fail")
	testing.expect_value(t, changelog_fragment_content_check("type: Added\n\n**X.** Y.\n"), "")

	testing.expect(t, roadmap_content_check("# Roadmap\n## Later\n## Now\n## Next\n") != "", "out-of-order headings must fail")
	testing.expect_value(t, roadmap_content_check("# Roadmap\n\n## Now\n\n## Next\n\n## Later\n"), "")
}
