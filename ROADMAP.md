# Roadmap

## Now

- **One build path with modus.** Replace the custom C module converter in `tests/harness.fm` with the command `modustool c-module` once modus has it. The C build of a module then has one place. [Design](src/md/c_packages.md)
- **modus reads its C programs from lexpkgs.** modus removes its copy of the glue of zstd, lua and sqlite and reads their recipes from lexpkgs, so each glue has one place. [Design](src/md/c_packages.md)

- **Native C compilation.** Compile the pinned C sources inside modus before packaging the libraries. [Design](src/md/c_packages.md)

## Next

- **Signed CI publication to `cache.modus.systems:5010`.** Build every catalog module reproducibly in CI, verify byte-for-byte agreement across independent builders, and publish signed `MODTREE2` outputs and realisations over TCP. [Design](src/md/architecture.md)
- **Automated release assembly in `tools/lexpkgs`.** Add a `release` subcommand that folds `changelog.d/` fragments into `CHANGELOG.md`, validates `ROADMAP.md`, and tags catalog snapshots.

## Later

- **Expanded graphics, archive, and text-shaping packages.** Add zero-POSIX packages for vector path rasterization, HarfBuzz-free shaping helpers, and deterministic archive inspection once application demand stabilizes.
