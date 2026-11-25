// stb_truetype: zero-POSIX memory-buffer font metrics and glyph rasterizer.
let
  default_build = {
    source  = here(),
    target  = "stb_truetype",
    defines = ["STBTT_STATIC"],
    heap    = 4 MiB,
  },
  release_build = default_build with { heap = 8 MiB },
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
      stores  = [store("stb_truetype", .read)],
    },
  }
