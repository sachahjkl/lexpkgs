let
  builder = module(blake3:adb4ae7adace60217041770aa936de871852606c0516740434939f7ff6f04e8a),
  library = module(blake3:741083d041aac6e00613bf97e5715e5d28591cc61b8a6aeb7e0d0aba0666c86b),
in
lexicon {
  about = "Compresses 4 by 4 texture blocks as BC4 or BC5.",
  license = "MIT OR Unlicense",
  source = here(),
  outputs = {
    default = described(recipe(builder, { library = library }), { about = "Builds the stb_dxt encoder module." }),
  },
  development = {
    modules = [builder],
    stores = [store("stb_dxt", .Read)],
  },
}
