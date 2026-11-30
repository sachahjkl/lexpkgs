// stb_vorbis: zero-POSIX memory-buffer Ogg Vorbis PCM decoder module.
let
  default_build = {
    source = here(),
    target = "stb_vorbis",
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
    stores = [store("stb_vorbis", .Read)],
  },
}
