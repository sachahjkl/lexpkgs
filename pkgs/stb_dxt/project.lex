let
  default_build = {
    source = here(),
    target = "stb_dxt",
    heap = 8 MiB,
  },
  release_build = default_build with { heap = 16 MiB },
in
lexicon {
  about = "Compresses 4 by 4 texture blocks as BC4 or BC5.",
  license = "MIT OR Unlicense",
  source = here(),
  outputs = {
    default = described(recipe(modus.catalog.modules.host, release_build), { about = "Builds the stb_dxt encoder module." }),
  },
  development = {
    modules = [modus.catalog.modules.host],
    stores = [store("stb_dxt", .Read)],
  },
}
