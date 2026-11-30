// zstd: zero-POSIX Zstandard 1.5.7 frame compressor and decompressor module.
let
  default_build = {
    source = here(),
    target = "zstd",
    heap = 8 MiB,
  },
  release_build = default_build with { heap = 16 MiB },
in
project {
  source = here(),
  outputs = {
    default = recipe(catalog.modules.host, release_build),
    source = here(),
  },
  development = {
    modules = [catalog.modules.host],
    stores = [store("zstd", .Read)],
  },
}
