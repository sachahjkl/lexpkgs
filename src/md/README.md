# Intent

`lexpkgs` is the modular, zero-POSIX package catalog for `modus`. Every package compiles into a freestanding, content-addressed `.module` artifact or `MODTREE2` program tree that accepts caller-lent memory buffers and explicit capabilities instead of ambient host I/O.

## Core invariants

- **Zero POSIX surface.** No source file under `pkgs/` or `glue/` includes POSIX headers (`unistd.h`, `fcntl.h`, `pthread.h`, `sys/*`, `stdio.h` file I/O) or calls host syscalls. The build refuses an instruction that reaches the host.
- **Real upstream code.** A C package compiles its upstream library from a pinned archive. An export does its job or gives a typed refusal; it never gives a success that did no work.
- **The module contract of modus.** Each parameter has a type of the description (`bytes`, `table`, `record`, `enum`, `text`, `integer`); an address is never an integer. Each export that can fail gives the call outcome and its value in two words, and fills the error record of the caller.
- **Explicit memory budgets.** The allocator of each upstream library takes its memory from an arena that the caller lends for the call.
- **One pin.** The recipe of a package holds the version, the hash and the license of its upstream source; the Lex declarations hold the project and its build values, in the forms that modus evaluates.
- **Signed object-cache distribution.** Built modules publish bottom-up to `cache.modus.systems:5010` over QUIC with Ed25519 realisations verified by BLAKE3 hashes.

## File Index

- [architecture.md](architecture.md) — Zero-POSIX module contracts, Lex recipe layout, program trees, refused alternatives, and `cache.modus.systems:5010` publication flow.
- [c_packages.md](c_packages.md) — The form of a C package, its error form and parameter types, its build and its tests with real data, and the move of zstd, lua and sqlite out of modus.
