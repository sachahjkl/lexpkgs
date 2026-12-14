// stb_vorbis: zero-POSIX memory-buffer Ogg Vorbis PCM decoder module.
let
  builder = module(blake3:df8721ad6a8f045399b2c964bebd7e156940d5965aebc3a923ce44c9a6b8dc8b),
  compiler = module(blake3:0b78d7667d93284aea9fbd9951daab0192e56083718a7e0de666993a314b863a),
  sources = module(blake3:f8946dade70d30d59f26a8164ef0084da97d5f79389b4405d216f1b59d4958f4),
in
lexicon {
  about = "Decodes Ogg Vorbis streams into interleaved 16-bit PCM samples.",
  license = "MIT OR Unlicense",
  source = here(),
  outputs = {
    default = described(recipe(builder, { compiler = compiler, sources = sources }), { about = "Builds the stb_vorbis decoder module." }),
  },
  development = {
    modules = [builder],
    stores = [store("stb_vorbis", .Read)],
  },
}
