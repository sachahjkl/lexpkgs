// lua: zero-POSIX sandboxed Lua 5.4.7 VM over a caller-lent arena.
// Excludes io, os, and dynamic C library loaders so scripts hold zero ambient authority.
let
  default_build = {
    source    = here(),
    target    = "lua",
    libraries = ["base", "coroutine", "table", "string", "math", "utf8"],
    heap      = 8 MiB,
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
      source  = here(),
    },
    console = {
      modules = [catalog.modules.host],
      stores  = [store("lua", .read)],
    },
  }
