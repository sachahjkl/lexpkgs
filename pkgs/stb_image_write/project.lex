// stb_image_write: zero-POSIX memory-callback PNG/TGA/BMP encoder module.
let
  default_build = {
    source = here(),
    target = "stb_image_write",
    heap = 8 MiB,
  },
  release_build = default_build with { heap = 16 MiB },
in
lexicon {
  about = "Encodes RGBA8 pixel buffers into PNG, BMP, and TGA images.",
  license = "MIT OR Unlicense",
  source = here(),
  outputs = {
    default = described(recipe(modus.catalog.modules.host, release_build), { about = "Builds the stb_image_write encoder module." }),
  },
  development = {
    modules = [modus.catalog.modules.host],
    stores = [store("stb_image_write", .Read)],
  },
}
