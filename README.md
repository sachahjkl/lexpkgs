<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="branding/lexpkgs_crates_transparent.png">
    <source media="(prefers-color-scheme: light)" srcset="branding/lexpkgs_crates_light_transparent.png">
    <img alt="lexpkgs" src="branding/lexpkgs_crates_light_transparent.png" width="256">
  </picture>
</h1>

A catalog of reproducible, sandboxed software libraries published as content-addressed modules.

## Overview

`lexpkgs` provides reusable libraries for graphics, typography, audio decoding, audio mixing, relational storage, scripting, compression, and application helpers. Every package declares its exact inputs in Lex, builds without host filesystem or thread side effects, and targets `cache.modus.systems:5010` for signed content-addressed distribution.

### Packages

With `modustool` on your PATH, run `lexpkgs search SQL database` from this checkout. It searches the descriptions in `project.lex` without building packages.

Search by name, category, alias or task in [the package index](search.tsv). Keep one tab-separated row per package in directory name order. Run `lexpkgs check` after each change.

| Package | Role |
|---|---|
| `pkgs/modus_sdk/` | Application helper package for capability checks, program-tree asset lookups, and linear arenas |
| `pkgs/stb_dxt/` | BC4 and BC5 texture block encoder |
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
lexpkgs list
lexpkgs check
lexpkgs native-inputs build/native
lexpkgs test
lexpkgs build --system ../kernel
lexpkgs verify --system ../kernel --cache 141.94.218.228:5010
```

From the checkout, run `nix develop -c lexpkgs native-inputs DIR`.
The command writes four modus contract headers, `stb_dxt.h`, `stb_image.h` and `stb_image_write.h` directly in DIR.
It also creates `DIR/NAME/` for `stb_truetype`, `stb_vorbis`, `miniaudio`, `zstd`, `lua` and `sqlite`.
Each directory contains upstream headers and only the C files that the recipe compiles.
Nix verifies the archives and applies the recipe patches first.
Each `DIR/NAME.files` lists paths relative to `DIR/NAME/` in byte order, one path per line, without hashes.
Use a fresh DIR. If the command cannot read an input, it leaves DIR unchanged.
The native builder takes the adapters and glue from its pinned lexpkgs tree.
This command runs no C compiler.

Use a modus checkout that provides `modustool cache-libraries`.
`build` prepares the pinned sources and compiles the callable SDK.
Each C recipe runs its compiler in an isolated builder inside modus.
The guest tests the exports and checks a second build from the cache.
The SDK recipe packages the callable module.
`verify` needs the current catalog and the public key in the modus checkout.

To publish, give the absolute path to the cache signing key:

```
lexpkgs publish --system ../kernel --cache 141.94.218.228:5010 --signer-key /path/to/cache_signing_key
```

Add one package name after the command to select its output.
Publication repeats the build before signing. The cache uses TCP.
Each signature binds the recipe to its output tree. A C recipe identifies the builder, compiler and complete sources by BLAKE3.

To build the tool directly with Formula:

```
formula --release --out build build tools/lexpkgs/build.fm
./build/lexpkgs check
```

`test` builds each C package into a module with the toolchain of the pinned modus, loads it, and runs its tests with real data (`tests/`). `nix flake check` runs the same tests in the check `packages-test`.

## Project files

- `CHANGELOG.md` and `changelog.d/`: release record and pending user-visible change fragments.
- `ROADMAP.md`: planned catalog work.
- `src/md/README.md`: architectural intent and file index.
- `AGENTS.md`: repository rules for contributors and agents.
- `glue/`: the C glue that each C package shares.
- `tests/`: the tests of the C packages and their harness.
- `branding/`: the marks of lexpkgs, generated by the modus tool.
