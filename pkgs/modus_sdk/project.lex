// modus_sdk: freestanding Odin SDK helper package for native modus applications.
let
  default_build = {
    source = here(),
    target = "modus_sdk",
    heap   = 2 MiB,
  },
  release_build = default_build with { heap = 4 MiB },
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
      stores  = [store("modus_sdk", .read)],
    },
  }
