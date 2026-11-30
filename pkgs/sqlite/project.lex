// sqlite: zero-POSIX SQLite 3.54.1 store-backed VFS module (SQLITE_OS_OTHER=1).
let
  default_build = {
    source = here(),
    target = "sqlite",
    heap = 16 MiB,
  },
  release_build = default_build with { heap = 32 MiB },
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
    stores = [store("sqlite", .read)],
  },
}
