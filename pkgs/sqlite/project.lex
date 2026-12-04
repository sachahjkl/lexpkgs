// sqlite: zero-POSIX SQLite 3.54.1 store-backed VFS module (SQLITE_OS_OTHER=1).
let
  default_build = {
    source = here(),
    target = "sqlite",
    heap = 16 MiB,
  },
  release_build = default_build with { heap = 32 MiB },
in
lexicon {
  about = "Provides a store-backed relational database engine with dirty-range tracking.",
  license = "blessing",
  source = here(),
  outputs = {
    default = described(recipe(modus.catalog.modules.host, release_build), { about = "Builds the SQLite module." }),
  },
  development = {
    modules = [modus.catalog.modules.host],
    stores = [store("sqlite", .Read)],
  },
}
