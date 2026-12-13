// stb_truetype: zero-POSIX memory-buffer font metrics and glyph rasterizer.
let
  builder = module(blake3:adb4ae7adace60217041770aa936de871852606c0516740434939f7ff6f04e8a),
  library = module(blake3:d90ed3d32db3c2d343d0b5a2b3ffa5f5be71d961b20713e96555481b11accf29),
in
lexicon {
  about = "Reads TrueType font metrics and rasterizes glyph alpha bitmaps.",
  license = "MIT OR Unlicense",
  source = here(),
  outputs = {
    default = described(recipe(builder, { library = library }), { about = "Builds the stb_truetype rasterizer module." }),
  },
  development = {
    modules = [builder],
    stores = [store("stb_truetype", .Read)],
  },
}
