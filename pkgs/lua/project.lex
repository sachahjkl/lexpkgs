// lua: zero-POSIX sandboxed Lua 5.4.7 VM over a caller-lent arena.
// Excludes io, os, and dynamic C library loaders so scripts hold zero ambient authority.
let
  builder = module(blake3:df8721ad6a8f045399b2c964bebd7e156940d5965aebc3a923ce44c9a6b8dc8b),
  compiler = module(blake3:0b78d7667d93284aea9fbd9951daab0192e56083718a7e0de666993a314b863a),
  sources = module(blake3:9e9e62947917aa9f112dfffb3e4a9c38fbec983e437119942670b39d5ff2930a),
in
lexicon {
  about = "Runs sandboxed Lua scripts over a caller-lent arena.",
  license = "MIT",
  source = here(),
  outputs = {
    default = described(recipe(builder, { compiler = compiler, sources = sources }), { about = "Builds the sandboxed Lua module." }),
  },
  development = {
    modules = [builder],
    stores = [store("lua", .Read)],
  },
}
