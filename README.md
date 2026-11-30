# lexpkgs

A catalog of reproducible, sandboxed software libraries published as content-addressed modules.

## Overview

`lexpkgs` provides reusable libraries for graphics, typography, audio decoding, audio mixing, relational storage, scripting, compression, and application helpers. Every package declares its exact inputs in Lex, builds without host filesystem or thread side effects, and targets `cache.modus.systems:5010` for signed content-addressed distribution.

### Packages

| Package | Role |
|---|---|
| `pkgs/modus_sdk/` | Application helper package for capability checks, program-tree asset lookups, and linear arenas |
| `pkgs/stb_image/` | PNG, BMP and TGA decoder into RGBA pixels |
| `pkgs/stb_image_write/` | PNG, BMP and TGA encoder of RGBA pixels |
| `pkgs/stb_truetype/` | Font metrics and glyph rasterizer |
| `pkgs/stb_vorbis/` | Ogg Vorbis decoder into 16-bit samples |
| `pkgs/miniaudio/` | Audio resampler and mixer for sound rings |
| `pkgs/sqlite/` | Store-backed relational database engine with dirty-range tracking |
| `pkgs/lua/` | Sandboxed scripting runtime over a caller-lent arena |
| `pkgs/zstd/` | Frame compressor and decompressor with checksum verification |

Each C package compiles its upstream library from a pinned archive with the thin libc of modus, and describes its exports for the module contract of modus: typed parameters, and an error record for each failure. The form is in [`src/md/c_packages.md`](src/md/c_packages.md).

### Technical rules

- **Zero POSIX compatibility.** Packages never include POSIX headers (`unistd.h`, `fcntl.h`, `pthread.h`, `sys/*`, `stdio.h` file I/O) and never call host ambient I/O. Every external byte crosses an explicit memory buffer or capability handle.
- **One pin.** The recipe of each C package pins its upstream archive, its hash and its license; `project.lex` and `pins.lex` declare each project in the Lex forms that modus evaluates.
- **Signed publication.** Built module trees and realisations publish to `cache.modus.systems:5010` with Ed25519 signatures and BLAKE3 verification.

## Use

Enter the Nix development shell and run the catalog tool:

```
nix develop
odin run tools/lexpkgs -- list
odin run tools/lexpkgs -- check
odin run tools/lexpkgs -- test
odin run tools/lexpkgs -- publish
```

`test` builds each C package into a module with the toolchain of the pinned modus, loads it, and runs its tests with real data (`tests/`). `nix flake check` runs the same tests in the check `packages-test`.

## Project files

- `CHANGELOG.md` and `changelog.d/`: release record and pending user-visible change fragments.
- `ROADMAP.md`: planned catalog work.
- `src/md/README.md`: architectural intent and file index.
- `AGENTS.md`: repository rules for contributors and agents.
- `glue/`: the C glue that each C package shares.
- `tests/`: the tests of the C packages and their harness.
