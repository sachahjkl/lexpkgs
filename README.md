# lexpkgs

A catalog of reproducible, sandboxed software libraries published as content-addressed modules.

## Overview

`lexpkgs` provides reusable libraries for graphics, typography, audio decoding, audio mixing, relational storage, scripting, compression, and application helpers. Every package declares its exact inputs in Lex, builds without host filesystem or thread side effects, and targets `cache.modus.systems:5010` for signed content-addressed distribution.

### Packages

| Package | Role |
|---|---|
| `pkgs/modus_sdk/` | Application helper package for capability checks, program-tree asset lookups, and linear arenas |
| `pkgs/stb_image/` | Memory-buffer RGBA image decoder |
| `pkgs/stb_image_write/` | Memory-callback PNG, TGA, and BMP image encoder |
| `pkgs/stb_truetype/` | Memory-buffer font metrics and glyph rasterizer |
| `pkgs/stb_vorbis/` | Memory-buffer Ogg Vorbis PCM decoder |
| `pkgs/miniaudio/` | Zero-I/O audio resampler, mixer, and buffer processor for sound rings |
| `pkgs/sqlite/` | Store-backed relational database engine with dirty-range tracking |
| `pkgs/lua/` | Sandboxed scripting runtime over a caller-lent arena |
| `pkgs/zstd/` | Frame compressor and decompressor with checksum verification |

### Technical rules

- **Zero POSIX compatibility.** Packages never include POSIX headers (`unistd.h`, `fcntl.h`, `pthread.h`, `sys/*`, `stdio.h` file I/O) and never call host ambient I/O. Every external byte crosses an explicit memory buffer or capability handle.
- **Content-addressed declarations.** Top-level `project.lex` and `pins.lex`, and each package's `project.lex`, `pins.lex`, and `module.txt`, declare all inputs and build parameters in pure Lex.
- **Signed publication.** Built module trees and realisations publish to `cache.modus.systems:5010` with Ed25519 signatures and BLAKE3 verification.

## Use

Enter the Nix development shell and run the catalog tool:

```
nix develop
odin run tools/lexpkgs -- list
odin run tools/lexpkgs -- check
odin run tools/lexpkgs -- publish
```

## Project files

- `CHANGELOG.md` and `changelog.d/`: release record and pending user-visible change fragments.
- `ROADMAP.md`: planned catalog work.
- `src/md/README.md`: architectural intent and file index.
- `AGENTS.md`: repository rules for contributors and agents.
