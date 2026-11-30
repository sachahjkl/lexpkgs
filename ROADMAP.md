# Roadmap

## Now

- **One build path with modus.** Replace the import of the package `build` of the modus tool in `tests/harness.odin` with the command `modustool c-module` once modus has it. The C build of a module then has one place. [Design](src/md/c_packages.md)
- **modus reads its C programs from lexpkgs.** modus removes its copy of the glue of zstd, lua and sqlite and reads their recipes from lexpkgs, so each glue has one place. [Design](src/md/c_packages.md)

- **Outputs built by a builder of modus.** Each output names `catalog.modules.host`, which builds no C package. When modus has a builder that reads the recipe of a package, each output names it. [Design](src/md/c_packages.md)

## Next

- **Signed CI publication to `cache.modus.systems:5010`.** Build every catalog module reproducibly in CI, verify byte-for-byte agreement across independent builders, and publish signed `MODTREE2` outputs and realisations over QUIC. [Design](src/md/architecture.md)
- **A publication plan that builds C packages.** `publish` prints `modustool module-build` for each package; a C package needs the command of its recipe instead.
- **Automated release assembly in `tools/lexpkgs`.** Add a `release` subcommand that folds `changelog.d/` fragments into `CHANGELOG.md`, validates `ROADMAP.md`, and tags catalog snapshots.

## Later

- **Expanded graphics, archive, and text-shaping packages.** Add zero-POSIX packages for vector path rasterization, HarfBuzz-free shaping helpers, and deterministic archive inspection once application demand stabilizes.
