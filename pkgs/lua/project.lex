// lua: zero-POSIX sandboxed Lua 5.4.7 VM over a caller-lent arena.
// Excludes io, os, and dynamic C library loaders so scripts hold zero ambient authority.
let
  default_build = {
    source = here(),
    target = "lua",
    libraries = ["base", "coroutine", "table", "string", "math", "utf8"],
    heap = 8 MiB,
  },
  release_build = default_build with { heap = 16 MiB },
in
lexicon {
  about = "Runs sandboxed Lua scripts over a caller-lent arena.",
  license = "MIT",
  source = here(),
  outputs = {
    default = described(recipe(modus.catalog.modules.host, release_build), { about = "Builds the sandboxed Lua module." }),
  },
  development = {
    modules = [modus.catalog.modules.host],
    stores = [store("lua", .Read)],
  },
}
