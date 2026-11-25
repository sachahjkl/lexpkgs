// Freestanding application helper library for native modus modules.
// Provides zero-POSIX capability checks, linear arenas over caller-lent
// memory slices, and canonical MODTREE2 program-tree path validation.
package modus_sdk

// Closed status set returned by modus_sdk operations.
Sdk_Status :: enum u8 {
	Ok                 = 0,
	Empty_Input        = 1,
	Buffer_Too_Small   = 2,
	Alignment_Refused  = 3,
	Grant_Missing      = 4,
	Path_Refused       = 5,
	Asset_Name_Too_Long = 6,
}

// Explicit capability bits mirrored for ergonomic application preflight checks.
Capability_Right :: enum u8 {
	Read    = 0,
	Write   = 1,
	Execute = 2,
	Give    = 3,
}

Capability_Rights :: bit_set[Capability_Right; u32]

// Format property: canonical MODTREE2 entry names hold at most 255 UTF-8 bytes.
PROGRAM_TREE_ENTRY_NAME_LIMIT :: 255

// Format property: canonical program-tree subtrees under the root MODTREE2 node.
Program_Tree_Section :: enum u8 {
	Entry_Module  = 0,
	Helper_Module = 1,
	Read_Asset    = 2,
}

// Linear bump arena operating exclusively over a caller-lent byte slice.
// Eliminates global allocator state so every allocation stays inside an explicit budget.
Linear_Arena :: struct {
	backing: []u8,
	offset:  int,
}

// linear_arena_make binds a Linear_Arena to a caller-lent memory slice.
linear_arena_make :: proc "contextless" (backing: []u8) -> Linear_Arena {
	return Linear_Arena{backing = backing, offset = 0}
}

// linear_arena_remaining returns the unused byte count remaining in arena.
linear_arena_remaining :: proc "contextless" (arena: ^Linear_Arena) -> int {
	if arena == nil || arena.offset < 0 || arena.offset > len(arena.backing) {
		return 0
	}
	return len(arena.backing) - arena.offset
}

// linear_arena_reset reclaims every prior allocation in arena in constant time.
linear_arena_reset :: proc "contextless" (arena: ^Linear_Arena) {
	if arena != nil {
		arena.offset = 0
	}
}

// linear_arena_allocate carves a zeroed, power-of-two aligned slice from arena.
linear_arena_allocate :: proc "contextless" (arena: ^Linear_Arena, byte_count: int, alignment: int = 8) -> (slice_out: []u8, status: Sdk_Status) {
	if arena == nil || byte_count <= 0 {
		return nil, .Empty_Input
	}
	if alignment <= 0 || (alignment & (alignment - 1)) != 0 {
		return nil, .Alignment_Refused
	}
	aligned := (arena.offset + (alignment - 1)) &~ (alignment - 1)
	if aligned < arena.offset || byte_count > len(arena.backing) - aligned {
		return nil, .Buffer_Too_Small
	}
	slice_out = arena.backing[aligned : aligned + byte_count]
	for index in 0 ..< len(slice_out) {
		slice_out[index] = 0
	}
	arena.offset = aligned + byte_count
	return slice_out, .Ok
}

// capability_require verifies that held contains every required right before a call.
capability_require :: proc "contextless" (held: Capability_Rights, required: Capability_Rights) -> Sdk_Status {
	if (held & required) != required {
		return .Grant_Missing
	}
	return .Ok
}

// program_tree_entry_validate verifies one relative MODTREE2 entry name:
// non-empty, within 255 bytes, no path separators, no NUL bytes, and no "." or "..".
program_tree_entry_validate :: proc "contextless" (entry_name: string) -> Sdk_Status {
	if len(entry_name) == 0 {
		return .Empty_Input
	}
	if len(entry_name) > PROGRAM_TREE_ENTRY_NAME_LIMIT {
		return .Asset_Name_Too_Long
	}
	if entry_name == "." || entry_name == ".." {
		return .Path_Refused
	}
	for index in 0 ..< len(entry_name) {
		ch := entry_name[index]
		if ch == 0 || ch == '/' || ch == '\\' {
			return .Path_Refused
		}
	}
	return .Ok
}

// program_tree_section_prefix returns the canonical MODTREE2 directory prefix
// for each section of a modus program tree.
program_tree_section_prefix :: proc "contextless" (section: Program_Tree_Section) -> string {
	switch section {
	case .Entry_Module:
		return "module"
	case .Helper_Module:
		return "modules/"
	case .Read_Asset:
		return "assets/"
	}
	return ""
}
