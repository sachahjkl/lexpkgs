// stb_truetype: zero-POSIX memory-buffer font metrics and glyph rasterizer.
let
  default_build = {
    source = here(),
    target = "stb_truetype",
    heap = 4 MiB,
  },
  release_build = default_build with { heap = 8 MiB },
in
lexicon {
  about = "Reads TrueType font metrics and rasterizes glyph alpha bitmaps.",
  license = "MIT OR Unlicense",
  source = here(),
  outputs = {
    default = described(recipe(modus.catalog.modules.host, release_build), { about = "Builds the stb_truetype rasterizer module." }),
  },
  development = {
    modules = [modus.catalog.modules.host],
    stores = [store("stb_truetype", .Read)],
  },
}
