// stb_image: zero-POSIX memory-buffer RGBA image decoder module.
let
  default_build = {
    source = here(),
    target = "stb_image",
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
    stores = [store("stb_image", .Read)],
  },
}
