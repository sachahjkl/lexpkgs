// stb_image: zero-POSIX memory-buffer RGBA image decoder module.
let
  default_build = {
    source = here(),
    target = "stb_image",
    heap = 8 MiB,
  },
  release_build = default_build with { heap = 16 MiB },
in
lexicon {
  about = "Decodes PNG, BMP, and TGA images into RGBA8 pixel buffers.",
  license = "MIT OR Unlicense",
  source = here(),
  outputs = {
    default = described(recipe(modus.catalog.modules.host, release_build), { about = "Builds the stb_image decoder module." }),
  },
  development = {
    modules = [modus.catalog.modules.host],
    stores = [store("stb_image", .Read)],
  },
}
