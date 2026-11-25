// stb_vorbis: zero-POSIX memory-buffer Ogg Vorbis PCM decoder module.
let
  default_build = {
    source  = here(),
    target  = "stb_vorbis",
    defines = ["STB_VORBIS_NO_STDIO", "STB_VORBIS_NO_PUSHDATA_API"],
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
      stores  = [store("stb_vorbis", .read)],
    },
  }
