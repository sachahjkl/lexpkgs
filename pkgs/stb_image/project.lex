// stb_image: zero-POSIX memory-buffer RGBA image decoder module.
let
  default_build = {
    source   = here(),
    target   = "stb_image",
    defines  = ["STBI_NO_STDIO", "STBI_NO_LINEAR", "STBI_NO_HDR"],
    heap     = 8 MiB,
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
      stores  = [store("stb_image", .read)],
    },
  }
