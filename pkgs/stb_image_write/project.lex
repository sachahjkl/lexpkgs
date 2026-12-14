// stb_image_write: zero-POSIX memory-callback PNG/TGA/BMP encoder module.
let
  builder = module(blake3:df8721ad6a8f045399b2c964bebd7e156940d5965aebc3a923ce44c9a6b8dc8b),
  compiler = module(blake3:0b78d7667d93284aea9fbd9951daab0192e56083718a7e0de666993a314b863a),
  sources = module(blake3:9071111d8b1abec0948335f8dda693d8883ba50441d5999fd5220825cec061bb),
in
lexicon {
  about = "Encodes RGBA8 pixel buffers into PNG, BMP, and TGA images.",
  license = "MIT OR Unlicense",
  source = here(),
  outputs = {
    default = described(recipe(builder, { compiler = compiler, sources = sources }), { about = "Builds the stb_image_write encoder module." }),
  },
  development = {
    modules = [builder],
    stores = [store("stb_image_write", .Read)],
  },
}
