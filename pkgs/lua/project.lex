// lua: zero-POSIX sandboxed Lua 5.4.7 VM over a caller-lent arena.
// Excludes io, os, and dynamic C library loaders so scripts hold zero ambient authority.
let
  builder = module(blake3:adb4ae7adace60217041770aa936de871852606c0516740434939f7ff6f04e8a),
  library = module(blake3:f58df602d05d2e87233d62a3be25af299e8b081ed3f8f834c747827474b899d1),
in
lexicon {
  about = "Runs sandboxed Lua scripts over a caller-lent arena.",
  license = "MIT",
  source = here(),
  outputs = {
    default = described(recipe(builder, { library = library }), { about = "Builds the sandboxed Lua module." }),
  },
  development = {
    modules = [builder],
    stores = [store("lua", .Read)],
  },
}
