// zstd: zero-POSIX Zstandard 1.5.7 frame compressor and decompressor module.
let
  default_build = {
    source = here(),
    target = "zstd",
    heap = 8 MiB,
  },
  release_build = default_build with { heap = 16 MiB },
in
lexicon {
  about = "Compresses and decompresses Zstandard frames with checksum verification.",
  license = "BSD-3-Clause",
  source = here(),
  outputs = {
    default = described(recipe(modus.catalog.modules.host, release_build), { about = "Builds the Zstandard compression module." }),
  },
  development = {
    modules = [modus.catalog.modules.host],
    stores = [store("zstd", .Read)],
  },
}
