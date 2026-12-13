# Architecture

## Purpose

`lexpkgs` separates reusable third-party and SDK libraries from the core `modus` kernel repository while preserving `modus` guarantees: zero ambient authority, deterministic builds, typed module contracts, and cryptographic distribution.

## Design decisions

### Package discovery

`search.tsv` has one row per package in directory name order. Each row gives the directory name, category, space-separated search terms and a short description. Terms can match several packages. They never select a build input. The recipe remains the only source of the version and upstream pin. A search result does not prove that a cache holds a binary.

`lexpkgs search` delegates to `modustool lex search .`. The user searches
the outputs of this checkout, including aliases and nested declarations.
The command passes each word as a separate argument. The console and the
host use the same matcher. Only the cache uses the terms in `search.tsv`.

### Zero-POSIX buffer and capability contracts

Every package in `pkgs/` exposes an explicit buffer-in, buffer-out or store-VFS ABI:

- Codecs (`stb_image`, `stb_image_write`, `stb_truetype`, `stb_vorbis`, `zstd`) read caller-lent input bytes, allocate scratch space exclusively from a caller-lent arena, and append results to caller-lent output bytes. The form of each C package, its typed exports and its error record are in [c_packages.md](c_packages.md).
- Audio DSP (`miniaudio`) compiles the upstream miniaudio with device I/O, threading, stdio, and dynamic loading off (`MA_NO_DEVICE_IO`, `MA_NO_THREADING`, `MA_NO_STDIO`, `MA_NO_RUNTIME_LINKING`), and resamples and mixes samples into lent PCM buffers destined for `modus` sound rings.
- Embedded engines (`sqlite`, `lua`) run with `SQLITE_OS_OTHER=1` or pure-computation Lua libraries (`base`, `coroutine`, `table`, `string`, `math`, `utf8`), never exposing filesystem, process, or clock ambient access.
- `modus_sdk` is a freestanding Formula library package with zero host imports, offering typed capability validation, `MODTREE2` asset helpers, and linear arenas over caller-owned memory.

### Content-addressed Lex recipes and pins

- The recipe of each C package (`pkgs/<name>/<name>.recipe`) pins the upstream archive, its version, its SHA-256 hash and its license. `pins.lex` at the repository root and in each package holds the pins of the declaration inputs in the format of modus: `{}`, because no project of lexpkgs has a declaration input.
- Each release recipe names a library builder and an input module by BLAKE3. The compiler runs before the recipe. A changed module or builder requires an explicit pin update. A compiler change that reproduces every byte needs no new pin.
- A Formula package ships `module.txt` (its module name, imports and `library` flag) for `modustool module-build`. A C package ships its recipe and its manifest instead: the recipe says how to build it, and the manifest describes its exports.

### Program trees and signed publication

- Complex applications compose `lexpkgs` modules into canonical `MODTREE2` program trees (`module` entry binary, `modules/` helper `.module` entries, and `assets/` read-only data) without introducing any custom archive container.
- The guest reads the pinned module from a read-only store, validates its callable exports and writes a tree with one entry named module. The publisher checks the entire batch before upload. The cache client signs each recipe and output tree with Ed25519 over the framed TCP protocol. A separate read verifies the signature and all bytes.

## Refused alternatives

- **POSIX compatibility shim (`libc` / `musl` emulation).** Refused. Emulating ambient file descriptors, global `errno`, signals, and POSIX threads reintroduces ambient authority and hidden state machines.
- **Per-package custom archive format.** Refused. Canonical `MODTREE2` trees and BLAKE3 content addressing already express multi-module closures and deduplicate shared objects across packages.
- **Unpinned floating Git branches.** Each C recipe fixes the archive digest. Each Lex declaration fixes the module and builder digests.

## Subtle points

- Every numeric bound in adapter code must declare one of four kinds: **Computed**, **Plan value**, **Format property**, or **Inline capacity**.
- Closed format sets use explicit `enum` types in the manifest; an export refuses a word that names no member. Failures use the error record of the modus contract, not a status enum of each package.
- `lexpkgs check` enforces the zero-POSIX header ban and freestanding Formula import ban across every source file in `pkgs/` so regressions fail before any build runs.
