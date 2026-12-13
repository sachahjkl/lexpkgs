// stb_image_write: zero-POSIX memory-callback PNG/TGA/BMP encoder module.
let
  builder = module(blake3:adb4ae7adace60217041770aa936de871852606c0516740434939f7ff6f04e8a),
  library = module(blake3:4bd4cc90cb3a14e46e8e24e3f1fb7039d34e0a58ecc75843cd61d35dfd45d3b7),
in
lexicon {
  about = "Encodes RGBA8 pixel buffers into PNG, BMP, and TGA images.",
  license = "MIT OR Unlicense",
  source = here(),
  outputs = {
    default = described(recipe(builder, { library = library }), { about = "Builds the stb_image_write encoder module." }),
  },
  development = {
    modules = [builder],
    stores = [store("stb_image_write", .Read)],
  },
}
