# C packages

A C package of `lexpkgs` turns one C library of others into one modus module: the upstream source at a pinned hash, the glue that the module contract needs, and the description of the exports. This file is the design of the form of a C package, of its build and of its tests, and of the move of `zstd`, `lua` and `sqlite` out of the modus repository.

## Purpose

A C recipe binds three independent digests: the isolated builder, its compiler
and the complete ordered source object. The object includes the manifest,
adapter, upstream files, runtime and configuration. This lets a client verify
the build identity without trusting a module supplied by the publisher.
Only the Formula SDK uses a packaging recipe.

The texture encoder accepts one 4 by 4 block. Its one or two channels select BC4 or BC5. The block format fixes all sizes. A local output block keeps an overlapping input intact until compression ends. The caller can append a block without an allocator.

- A process of modus loads a library of others as its own module, and calls it through typed exports.
- Each export does what its description says. If it cannot do its job, it gives a typed refusal. It never gives a success that did no work.
- Each C package has one form: the same files, the same names, the same error form.

## Constraints

- **The module contract of modus** (`docs/MODULE_CONTRACT.md` of modus). A parameter has a type of the description: `Integer`, `Text`, `Record`, `Handle`, `Table`, `Bytes` or `Enum`. An address is never an `Integer`. An export that can fail takes the address of an error record as its last parameter, and gives the call outcome in `rax` and its value in `rdx` (`Modus_Answer`). The sign of a value means nothing.
- **Zero POSIX** ([architecture.md](architecture.md)). The glue includes no POSIX header. The upstream source reads the headers of the thin libc of modus only: memory streams, a heap over lent memory, no path, no clock.
- **Memory comes from the caller.** Each allocation of an upstream library comes from a heap over bytes that the caller lends for the call.
- **The version and the hash of an upstream source are in recipes only.** Two packages of one archive (the four stb packages) each pin it; `lexpkgs check` refuses two hashes for one archive, and a hash in a Lex file.

## The form of a C package

| File | What it holds |
|---|---|
| `pkgs/<name>/<name>.recipe` | The pin and the build: the archive, its SHA-256, its license, its root, the C files of the source, the glue, the patches, the forced headers, the definitions, the flags. The only place of the version and the hash |
| `pkgs/<name>/<name>.manifest` | The description of the exports, in the manifest format of modus |
| `pkgs/<name>/<name>_entry.c` | The exports |
| `pkgs/<name>/<name>_conf.h` | The configuration that each C file of the source reads first (`force_include`), when the library needs one |
| `pkgs/<name>/<name>_*.c`, `<name>_*.h` | Other glue of the package: the VFS of SQLite, the output of Lua, the C types of the manifest |
| `pkgs/<name>/patches/NNNN-<subject>.patch` | The changes of the source, in the order of their names |
| `pkgs/<name>/project.lex`, `pins.lex` | The Lex project of the package and the pins of its declaration inputs (`{}`: it has none), in the forms that modus reads. They never carry the version, the hash, the license or the definitions of the compile. `lexpkgs check` evaluates each one with the evaluator of the pinned modus and loads it as the projects service of modus does |
| `tests/<name>_test.fm` | The Formula test of the module with real data |

- **Names.** A C type of a package is `<Package>_<Name>` (`Zstd_Frame_Info`), a C constant is `<PACKAGE>_<NAME>` (`ZSTD_LEVEL_LIMIT`), and an export is `<package>_<verb>` (`zstd_compress`). A record and an enum of the manifest have the same `<Name>` as their C type without the package prefix. A name of the contract of modus keeps its prefix `Modus_` or `MODUS_`.
- **The contract headers are generated.** The glue includes `modus_types.h`, `modus_call_outcome.h`, `modus_errors.h`, and `modus_module.h`, generated from the Formula contract packages of modus. No package copies an outcome value or an error kind by hand.
- **The recipe names the C runtime.** The key `runtime: thin_libc` names the thin libc of modus. A recipe never lists files of the modus repository.
- **The flags of a module are not in the recipe.** The build gives the flags of each C file of a modus module (`outside_source.md` of modus). A recipe holds the flags and the definitions of its package only.
- **A C package has no `module.txt`.** Its recipe and its manifest give its name and its exports. `module.txt` stays the build file of a Formula package (`modus_sdk`).

## The error form

Each export that can fail has the same form:

```c
Modus_Answer zstd_decompress(const Modus_Table_Place *frame, Modus_Table_Place *content,
                             Modus_Table_Place *arena, Modus_Error_Record *error);
```

```
export zstd_decompress
  param frame: bytes(read)
  param content: bytes(append)
  param arena: bytes(change)
  result: integer
  error_record: Error_Record
```

- **The outcome and the value are two words.** `outcome` is a member of `call_outcome.Call_Outcome`. `value` is the result when `outcome` is `Succeeded`, and 0 otherwise.
- **The error record** is `errors.Error_Record` (56 bytes, seven `i64`). The export writes it on a failure only. `kind` and `unit` come from `errors.Kind` and `errors.Unit`. `argument` is the number of the parameter, from 1. `value`, `limit` and `found` follow the meaning of the kind. A code of the upstream library (a `ZSTD_ErrorCode`, a status of Lua, a result code of SQLite) goes in `found`.
- **The outcome of each failure:**

| Failure | Outcome | Kind | Fields |
|---|---|---|---|
| An empty input that the export needs | `Argument_Refused` | `Empty` | `argument` |
| A value out of its range (a level, a dimension, a codepoint) | `Argument_Refused` | `Out_Of_Range` | `value`, `limit` |
| An enum word that names no member | `Argument_Refused` | `Bad_Value` | `value` |
| An output that is too small | `Budget_Or_Capacity_Exhausted` | `Too_Small` | `value`: the free bytes; `limit`: the bytes needed, when known |
| An arena that cannot hold the work | `Budget_Or_Capacity_Exhausted` | `Full` | `value`: the arena bytes |
| Input data that the library refuses (a cut frame, a bad PNG) | `Data_Damaged` | `Damaged` | `found`: the code of the library |
| A library state that refuses the call (no open session) | `Wrong_State` | `State` | |

- **An output that does not fit.** The export writes nothing and fails with `Too_Small`. The record carries the needed bytes in `limit`, because an isolated caller copies nothing back from a call that failed.
- **Why the error record and not a status enum of each package.** The contract has one error form, which the console, `remote` and a process in any language read with one description. A status enum of each package is a second form. A status in the same word as a size is the defect that this design removes.

## The parameter types

| C memory | Manifest type | Rule |
|---|---|---|
| Input bytes | `bytes(read)` | The export reads `count` bytes |
| Output bytes | `bytes(append)` | The export writes from `count` and adds its count |
| Bytes that the export changes in place (a database) | `bytes(change)` | |
| Scratch memory for the heap of the library | `bytes(change)` | The heap lives in it for the call. No pointer into it stays after the return |
| A request of fixed fields | `record(<Name>)` | At most 256 bytes. The export copies it before it checks it |
| One answer row (dimensions, stream facts) | `table(<Name>, append)` | One row: a Record result cannot carry the outcome and a value together |
| A closed set (an output format) | `enum(<Name>)` | The export refuses a word that names no member |
| A text (SQL, a Lua script) | `text` | |
| A number | `integer` | |

- **What the manifest format lacks.** Nothing blocks the packages. Two gaps cost a copy: (1) each manifest declares its own `record Error_Record` with the seven fields of the contract, because `error_record:` names a record of the manifest; (2) a record field of a package enum is a plain integer. Proposal to modus: `error_record: errors` names the record of the contract.

## The build and the test

- **The flake** takes modus and Formula as inputs. It reads each recipe, fetches the archive at its hash, applies the patches, and gives the root of the source to the shells and to the checks as `<NAME>_SOURCE`. It gives `MODUS_SOURCE`, the pinned modus tree: the thin libc comes from `src/outside/c_programs/thin_libc` of that tree, and the Formula contract and Lex packages come from `src/library/` of that tree.
- **Native build inputs.** Nix supplies the same patched source roots as the module tests. Keep the image headers flat. Give each other library its own root so relative includes still resolve. Select C units by the recipe's `compile` lines: copying an archive also brings in host programs. For Lua and zstd, take headers from the library root and the directories of the selected units. Other libraries need at most one header each. Sort paths before writing each list so directory order cannot change a pin. Size the input arena from the selected files. Read every input before writing anything. The native builder supplies adapters and glue from its pinned lexpkgs tree.
- **The build of a module** follows the C build of modus: `clang` with the flags of the recipe, `ld.lld -r` into one relocatable object, then the ELF64-to-Modus converter with the manifest. The build refuses an undefined symbol, an instruction that reaches the host (`syscall`, `cpuid`, `rdtsc`, `in`, `out` and their kin), and a header outside the package, the source and the thin libc.
- **The test** loads each module with the module reader of modus (`modus:contract/module`: `validate`, `copy_segments`, `rebase`, `export_address`) and calls its exports with their typed signatures. It tests the edges and the refusals first: empty input, cut input, output too small, arena too small, a dimension past the limit. Then it runs real data:

| Package | Real data | Check |
|---|---|---|
| `stb_image` | The PNG suite of the stb archive | Each pixel equals the pixels of the pure-Formula reference PNG decoder in `tests/harness.fm` |
| `stb_image_write` | An image that the test draws | The PNG decoded by the reference PNG decoder, and the PNG, BMP and TGA decoded by `stb_image`, give the drawn pixels |
| `stb_truetype` | DejaVu Sans | The metrics equal the `head` and `hhea` tables that the test reads itself; a glyph has its box and its ink |
| `stb_vorbis` | A sound of the freedesktop sound theme | Channels, rate and frames of the stream; samples close to the decode of `libvorbis` |
| `zstd` | Text, random and repetitive bytes | The round trip gives the same bytes; a damaged frame fails its checksum |
| `miniaudio` | A sine of 1 kHz through 44100 and 48000 Hz, a constant signal, known signals to mix | The frame counts of miniaudio, the frequency and the level of the output, the sum, the gain and the clipping |
| `lua` | Scripts | Output, diagnostic and status; the heap is empty after `lua_close` |
| `sqlite` | SQL | Rows, cells and dirty ranges; `PRAGMA integrity_check` |

- **The seam with the tool of modus.** Today `tests/harness.fm` converts ELF64 objects into Modus modules directly using `modus:contract/module_file_writer`. The proposal to modus: a command `modustool c-module <recipe> <source root> <out>` that reads a recipe and does the compile, the checks and the conversion. Then the test calls the command, and the C build of a module has one place.

## The move of zstd, lua and sqlite

The glue of these three programs lives in the modus repository today (`src/outside/c_programs/{zstd,lua,sqlite}`, and three recipes in `src/outside/c_programs/recipes`). It moves to `pkgs/zstd`, `pkgs/lua` and `pkgs/sqlite`. The modus repository then holds no copy.

What modus must change:

1. **Remove** `src/outside/c_programs/zstd/`, `lua/`, `sqlite/` and `recipes/{zstd,lua,sqlite}.recipe`.
2. **Read lexpkgs as a source**: modus pins one revision of lexpkgs in its `pins.lex`, not as a flake input. Its reader of recipes reads `pkgs/<name>/<name>.recipe` and its patches there, and keeps the variables `SQLITE_SOURCE`, `LUA_SOURCE` and `ZSTD_SOURCE`. A variable `LEXPKGS_SOURCE` names the catalog for the readers of the recipes.
3. **The tests of modus that read the recipes** (`c_world_recipes.odin`, `c_world_chibicc.odin`, the module `bootstrap_probe`) read them from `LEXPKGS_SOURCE`. They test the C compiler and the assembler of modus on real C, so they stay in modus.
4. **`real_programs_test.odin` leaves modus.** Its build with the clang of the host and its runs of SQL, Lua and zstd are the tests of `tests/` in lexpkgs.
5. **The thin libc stays in modus.** It is the C runtime of the platform, and the test programs of `c_programs` use it. A recipe names it with `runtime: thin_libc`.
6. **New in modus**: the command `modustool c-module` (above), and the form `error_record: errors` of the manifest.

- **Why modus pins lexpkgs as a plain source.** lexpkgs takes modus as a flake input for its tool, its headers and its thin libc. With a flake input in each direction, each lock file holds the other one. As a source pinned in `pins.lex`, modus pins one commit of lexpkgs, and no lock holds a cycle.
- **The VFS of the test programs of modus.** The programs of `src/outside/c_programs/programs` of modus use a VFS without SQLite. modus keeps its own copy under another name; `pkgs/sqlite/sqlite_vfs.c` serves SQLite only.
- **Which pin decides.** modus pins one revision of lexpkgs, and that revision pins its own revision of modus, which can lag. Only the pin of lexpkgs in modus decides what modus builds; the pin of modus in lexpkgs decides only the toolchain of the tests of lexpkgs.
- **Why modus does not take the modules from lexpkgs.** The system build holds no C program (`src/md/features/c_compiler.md` of modus: "The C programs as modules of the system build" is a refused form). Only the tests of the C compiler of modus read the three programs, and they read sources, not modules.

## Refused alternatives

- **A status enum of each package returned in the value word.** Refused: one number held a negative status or a positive size. The contract gives two words and an error record.
- **`integer` for an address in the manifest.** Refused: the description loses the direction and the size, the console cannot build the call, and an isolated call cannot copy the memory.
- **A probe of the header that answers for a decode.** Refused: a decode that wrote no pixel gave a success.
- **A copy of the glue in both repositories.** Refused: two copies drift. The glue has one place: lexpkgs.
- **The thin libc in lexpkgs.** Refused: the test programs of modus use it, and lexpkgs would then be an input of the modus build, not only of its tests.

## Subtle points

- **Native miniaudio atomics.** Disabling threads leaves the atomic operations in the header. chibicc accepts basic assembly only. Use its exchange and compare-and-swap primitives at each width. A failed comparison supplies the next value for a retry. Keep the upstream implementation for other compilers.

- **A heap per call.** The glue makes the heap over the arena at the start of each call. The heap is empty at the end of the call: the test checks it. SQLite keeps a session between calls, so it keeps its heap in the memory of the module, bounded per session.
- **Static state.** A module is loaded once in its process, so a C library sees the state of its last call. Each glue sets the state it uses at the start of each call.
- **Bounds.** Each bound in the glue names its kind: **Computed**, **Plan value**, **Format property** or **Inline capacity**.
