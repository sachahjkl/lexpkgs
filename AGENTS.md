# Rules for agents working on lexpkgs

Read `src/md/README.md` and `src/md/architecture.md` before changing any package or tool.

## Zero-POSIX rule

- Packages in `pkgs/` must never provide or depend on POSIX compatibility.
- Never include `unistd.h`, `fcntl.h`, `pthread.h`, `sys/*`, `dirent.h`, `dlfcn.h`, `signal.h`, `termios.h`, `netdb.h`, `arpa/*`, `netinet/*`, `poll.h`, or `stdio.h` file I/O in `pkgs/`.
- Every C or Odin library module must operate on caller-lent memory buffers, explicit capability handles, or store VFS callbacks.
- Freestanding Odin packages in `pkgs/` must not import `core:*` packages outside `#+build !freestanding` tests.

## Code and naming

- Use Controlled Technical Language in all prose and comments: short active sentences, one term per concept, and only `can`, `will`, and `must` as modal verbs.
- Use long, descriptive names made of complete words.
- Represent closed sets as `enum` types; convert transport words at one boundary and refuse unknown values.
- Document every bound as one of four kinds: **Computed**, **Plan value**, **Format property**, or **Inline capacity**.
- Write comments that explain why, not what. Commit under the owner's git identity with no AI attribution.

## Automation

- Put all repository automation in `tools/lexpkgs/` using the Odin standard library only.
- Run commands with `odin run tools/lexpkgs -- <command>` (`list`, `check`, `publish`).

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
