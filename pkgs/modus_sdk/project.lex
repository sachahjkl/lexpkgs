// modus_sdk: freestanding Formula SDK helper package for native modus applications.
let
  default_build = {
    source = here(),
    target = "modus_sdk",
    heap = 2 MiB,
  },
  release_build = default_build with { heap = 4 MiB },
in
lexicon {
  about = "Provides freestanding capability checks, linear arenas, and program-tree path validation.",
  license = "MIT",
  source = here(),
  outputs = {
    default = described(recipe(modus.catalog.modules.host, release_build), { about = "Builds the modus_sdk helper module." }),
  },
  development = {
    modules = [modus.catalog.modules.host],
    stores = [store("modus_sdk", .Read)],
  },
}
