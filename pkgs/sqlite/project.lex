// sqlite: zero-POSIX SQLite 3.54.1 store-backed VFS module (SQLITE_OS_OTHER=1).
let
  default_build = {
    source  = here(),
    target  = "sqlite",
    defines = [
      "SQLITE_OS_OTHER=1",
      "SQLITE_THREADSAFE=0",
      "SQLITE_OMIT_LOAD_EXTENSION=1",
      "SQLITE_OMIT_LOCALTIME=1",
      "SQLITE_OMIT_WAL=1",
      "SQLITE_OMIT_SHARED_CACHE=1",
      "SQLITE_TEMP_STORE=3",
      "SQLITE_ENABLE_MEMSYS5=1",
    ],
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
      source  = here(),
    },
    console = {
      modules = [catalog.modules.host],
      stores  = [store("sqlite", .read)],
    },
  }
