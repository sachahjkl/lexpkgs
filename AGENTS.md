# Rules for agents working on lexpkgs

Read `src/md/README.md` and `src/md/architecture.md` before changing any package or tool.

## Zero-POSIX rule

- Packages in `pkgs/` must never provide or depend on POSIX compatibility.
- Never include `unistd.h`, `fcntl.h`, `pthread.h`, `sys/*`, `dirent.h`, `dlfcn.h`, `signal.h`, `termios.h`, `netdb.h`, `arpa/*`, `netinet/*`, `poll.h`, or `stdio.h` file I/O in `pkgs/`.
- Every C or Formula library module must operate on caller-lent memory buffers, explicit capability handles, or store VFS callbacks.
- Freestanding Formula packages in `pkgs/` must not import host OS packages (`formula:os`, `formula:linux`, `formula:windows`, `formula:net`, `formula:http`, `formula:socket`, `formula:tls`, `formula:threads`) outside `#+build !freestanding` tests.

## C packages

- Follow `src/md/c_packages.md`: `<name>.recipe` (the only pin), `<name>.manifest`, `<name>_entry.c`, optional `<name>_conf.h` and `patches/`.
- Compile the real upstream library. Never write a stub, a placeholder comment or a false success: an export that cannot do its job gives a typed refusal.
- Type each manifest parameter (`bytes(...)`, `table(...)`, `record(...)`, `enum(...)`, `text`). Never type an address as `integer`.
- Each export that can fail takes the error record of the modus contract as its last parameter and returns `Modus_Answer`.
- Each package has `tests/<name>_test.fm` with real data, edges and refusals first. Run `lexpkgs test` in `nix develop`.

## Code and naming

- Use Controlled Technical Language in all prose and comments: short active sentences, one term per concept, and only `can`, `will`, and `must` as modal verbs.
- Use long, descriptive names made of complete words.
- Represent closed sets as `enum` types; convert transport words at one boundary and refuse unknown values.
- Use strong domain types (`distinct`, `enum`, `bit_set`) and zero mutable package globals in tools and freestanding libraries.
- Document every bound as one of four kinds: **Computed**, **Plan value**, **Format property**, or **Inline capacity**.
- Write comments that explain why, not what. Commit under the owner's git identity with no AI attribution.

## Automation

- Put all repository automation in `tools/lexpkgs/` using pure Formula (zero Odin, zero libc).
- Build the tool with `formula --release --out build build tools/lexpkgs/build.fm` and run `./build/lexpkgs <command>` (`list`, `check`, `test`, `publish`).

## Changelog

- Keep `CHANGELOG.md` in [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/) format with Semantic Versioning.
- Do not edit `CHANGELOG.md` by hand; add one fragment per user-visible change in `changelog.d/<yyyymmdd-hhmmss>-<subject>.md` (`changelog.d/README.md`).

## Roadmap

- Keep planned work in `ROADMAP.md` using `# Roadmap` with `## Now`, `## Next`, and `## Later` (and optional `## Maybe`), plain Markdown, no dates, and links to intent files in `src/md/`.
- Remove a roadmap item in the same commit as its changelog fragment when completed.

## Intent

- Keep design intent in `src/md/` following <https://srcmd.org>.
- `src/md/README.md` holds the technical overview and `## File Index` listing every other file in `src/md/`.
- Update intent files in the same commit as design changes.
