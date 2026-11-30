// miniaudio: the resampler and the mixer of miniaudio for modus audio rings.
let
  default_build = {
    source = here(),
    target = "miniaudio",
    heap = 8 MiB,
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
    source = here(),
  },
  console = {
    modules = [catalog.modules.host],
    stores = [store("miniaudio", .read)],
  },
}
