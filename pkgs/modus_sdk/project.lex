// modus_sdk: freestanding Formula SDK helper package for native modus applications.
let
  builder = module(blake3:adb4ae7adace60217041770aa936de871852606c0516740434939f7ff6f04e8a),
  library = module(blake3:e4ea22affb4a5ffda599231098058a9d04f9022846a973ce1bf2dba8405bf467),
in
lexicon {
  about = "Provides freestanding capability checks, linear arenas, and program-tree path validation.",
  license = "MIT",
  source = here(),
  outputs = {
    default = described(recipe(builder, { library = library }), { about = "Builds the modus_sdk helper module." }),
  },
  development = {
    modules = [builder],
    stores = [store("modus_sdk", .Read)],
  },
}
