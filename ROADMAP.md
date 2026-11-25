# Roadmap

## Now

- **Initial catalog and validation tool.** Publish the nine foundational zero-POSIX packages (`modus_sdk`, `stb_image`, `stb_image_write`, `stb_truetype`, `stb_vorbis`, `miniaudio`, `sqlite`, `lua`, `zstd`) with complete Lex declarations and automated catalog checks. [Design](src/md/architecture.md)

## Next

- **Signed CI publication to `cache.modus.systems:5010`.** Build every catalog module reproducibly in CI, verify byte-for-byte agreement across independent builders, and publish signed `MODTREE2` outputs and realisations over QUIC. [Design](src/md/architecture.md)
- **Automated release assembly in `tools/lexpkgs`.** Add a `release` subcommand that folds `changelog.d/` fragments into `CHANGELOG.md`, validates `ROADMAP.md`, and tags catalog snapshots.

## Later

- **Expanded graphics, archive, and text-shaping packages.** Add zero-POSIX packages for vector path rasterization, HarfBuzz-free shaping helpers, and deterministic archive inspection once application demand stabilizes.
- **Per-package golden test vectors.** Ship deterministic input/output fixtures for every codec and runtime module so consumers can verify outputs offline.
