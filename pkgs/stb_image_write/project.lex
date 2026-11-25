// stb_image_write: zero-POSIX memory-callback PNG/TGA/BMP encoder module.
let
  default_build = {
    source  = here(),
    target  = "stb_image_write",
    defines = ["STBIW_NO_STDIO"],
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
      stores  = [store("stb_image_write", .read)],
    },
  }
