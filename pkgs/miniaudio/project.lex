// miniaudio: the resampler and the mixer of miniaudio for modus audio rings.
let
  builder = module(blake3:df8721ad6a8f045399b2c964bebd7e156940d5965aebc3a923ce44c9a6b8dc8b),
  compiler = module(blake3:0b78d7667d93284aea9fbd9951daab0192e56083718a7e0de666993a314b863a),
  sources = module(blake3:74f88e50189bc0597b6f9a9bff44d60d4add280b4d94e46c118b4a058b890dd0),
in
lexicon {
  about = "Resamples and mixes interleaved 16-bit PCM audio buffers.",
  license = "MIT-0 OR Unlicense",
  source = here(),
  outputs = {
    default = described(recipe(builder, { compiler = compiler, sources = sources }), { about = "Builds the miniaudio module." }),
  },
  development = {
    modules = [builder],
    stores = [store("miniaudio", .Read)],
  },
}
