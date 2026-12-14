// stb_truetype: zero-POSIX memory-buffer font metrics and glyph rasterizer.
let
  builder = module(blake3:df8721ad6a8f045399b2c964bebd7e156940d5965aebc3a923ce44c9a6b8dc8b),
  compiler = module(blake3:0b78d7667d93284aea9fbd9951daab0192e56083718a7e0de666993a314b863a),
  sources = module(blake3:a62e6cf1e912b00c37ea97ad3752a7d2d4578b8aced78ad63f2f98092099efae),
in
lexicon {
  about = "Reads TrueType font metrics and rasterizes glyph alpha bitmaps.",
  license = "MIT OR Unlicense",
  source = here(),
  outputs = {
    default = described(recipe(builder, { compiler = compiler, sources = sources }), { about = "Builds the stb_truetype rasterizer module." }),
  },
  development = {
    modules = [builder],
    stores = [store("stb_truetype", .Read)],
  },
}
