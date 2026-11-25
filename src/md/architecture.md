# Architecture

## Purpose

`lexpkgs` separates reusable third-party and SDK libraries from the core `modus` kernel repository while preserving `modus` guarantees: zero ambient authority, deterministic builds, typed module contracts, and cryptographic distribution.

## Design decisions

### Zero-POSIX buffer and capability contracts

Every package in `pkgs/` exposes an explicit buffer-in, buffer-out or store-VFS ABI:

- Codecs (`stb_image`, `stb_image_write`, `stb_truetype`, `stb_vorbis`, `zstd`) read caller-lent input slices, allocate scratch space exclusively from a caller-lent arena, and write results into caller-lent output slices.
- Audio DSP (`miniaudio`) disables device I/O, threading, stdio, and dynamic loading (`MA_NO_DEVICE_IO`, `MA_NO_THREADING`, `MA_NO_STDIO`, `MA_NO_RUNTIME_LINKING`) and mixes samples strictly into lent PCM buffers destined for `modus` sound rings.
- Embedded engines (`sqlite`, `lua`) run with `SQLITE_OS_OTHER=1` or pure-computation Lua libraries (`base`, `coroutine`, `table`, `string`, `math`, `utf8`), never exposing filesystem, process, or clock ambient access.
- `modus_sdk` is a freestanding Odin library package with zero `core:*` imports, offering typed capability validation, `MODTREE2` asset helpers, and linear arenas over caller-owned memory.

### Content-addressed Lex recipes and pins

- `pins.lex` at the repository root and in each package pins the upstream URL, version, SHA-256 source hash, license identifier, and cache target (`cache.modus.systems:5010`).
- `project.lex` uses `let ... in project { ... }` with `here()`, checked size units (`MiB`, `KiB`), strict `with` overrides, and `recipe(...)` declarations so changing any source or compiler byte changes the recipe hash.
- Every package ships `module.txt` declaring its exact module name, imports, defines, and `library` flag so `modustool module-build` and `c_builder` read one authoritative specification.

### Program trees and QUIC publication

- Complex applications compose `lexpkgs` modules into canonical `MODTREE2` program trees (`module` entry binary, `modules/` helper `.module` entries, and `assets/` read-only data) without introducing any custom archive container.
- Publication targets `cache.modus.systems:5010` over QUIC (ALPN `modus-object-cache`). Objects upload bottom-up (leaf blobs before `MODTREE2` tree nodes) followed by Ed25519-signed `Realisation_Record` entries.

## Refused alternatives

- **POSIX compatibility shim (`libc` / `musl` emulation).** Refused. Emulating ambient file descriptors, global `errno`, signals, and POSIX threads reintroduces ambient authority and hidden state machines.
- **Per-package custom archive format.** Refused. Canonical `MODTREE2` trees and BLAKE3 content addressing already express multi-module closures and deduplicate shared objects across packages.
- **Unpinned floating Git branches.** Refused. Every upstream input carries a pinned version and content digest in `pins.lex` so `verify` builds reproduce byte for byte.

## Subtle points

- Every numeric bound in adapter code must declare one of four kinds: **Computed**, **Plan value**, **Format property**, or **Inline capacity**.
- Closed status and format sets use explicit `enum` types; transport words convert at one boundary and refuse unknown values.
- `tools/lexpkgs -- check` enforces the zero-POSIX header ban across every source file in `pkgs/` so regressions fail before any build runs.
