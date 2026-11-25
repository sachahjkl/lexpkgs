# Intent

`lexpkgs` is the modular, zero-POSIX package catalog for `modus`. Every package compiles into a freestanding, content-addressed `.module` artifact or `MODTREE2` program tree that accepts caller-lent memory buffers and explicit capabilities instead of ambient host I/O.

## Core invariants

- **Zero POSIX surface.** No source file under `pkgs/` includes POSIX headers (`unistd.h`, `fcntl.h`, `pthread.h`, `sys/*`, `stdio.h` file I/O) or calls host syscalls.
- **Explicit memory budgets.** Every C adapter binds its allocator to a caller-lent arena buffer and refuses oversized allocations cleanly with a typed status enum.
- **Reproducible Lex declarations.** Top-level `project.lex` and `pins.lex`, together with each package's `project.lex`, `pins.lex`, and `module.txt`, pin upstream versions, archive digests, and builder arguments with checked units.
- **Signed object-cache distribution.** Built modules publish bottom-up to `cache.modus.systems:5010` over QUIC with Ed25519 realisations verified by BLAKE3 hashes.

## File Index

- [architecture.md](architecture.md) — Zero-POSIX module contracts, Lex recipe layout, program trees, refused alternatives, and `cache.modus.systems:5010` publication flow.
