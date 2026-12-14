let
  builder = module(blake3:df8721ad6a8f045399b2c964bebd7e156940d5965aebc3a923ce44c9a6b8dc8b),
  compiler = module(blake3:0b78d7667d93284aea9fbd9951daab0192e56083718a7e0de666993a314b863a),
  sources = module(blake3:14b69d3c5510cc9a5d71b4402d6cf2322581301b3f065cc0bd064520565abdf9),
in
lexicon {
  about = "Compresses 4 by 4 texture blocks as BC4 or BC5.",
  license = "MIT OR Unlicense",
  source = here(),
  outputs = {
    default = described(recipe(builder, { compiler = compiler, sources = sources }), { about = "Builds the stb_dxt encoder module." }),
  },
  development = {
    modules = [builder],
    stores = [store("stb_dxt", .Read)],
  },
}
