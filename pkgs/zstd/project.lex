// zstd: zero-POSIX Zstandard 1.5.7 frame compressor and decompressor module.
let
  default_build = {
    source  = here(),
    target  = "zstd",
    defines = ["ZSTD_DISABLE_ASM=1"],
    heap    = 8 MiB,
  },
  release_build = default_build with { heap = 16 MiB },
in
  project {
    source = here(),
    inputs = {
      modus = catalog,
    },
    outputs = {
      default = recipe(catalog.modules.host, release_build),
      source  = here(),
    },
    console = {
      modules = [catalog.modules.host],
      stores  = [store("zstd", .read)],
    },
  }
