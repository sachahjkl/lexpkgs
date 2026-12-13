// stb_image: zero-POSIX memory-buffer RGBA image decoder module.
let
  builder = module(blake3:adb4ae7adace60217041770aa936de871852606c0516740434939f7ff6f04e8a),
  library = module(blake3:834cf3b3363666fbf1f0cb50bd7398352e08fc3f27f35814314f2ac79de9fd80),
in
lexicon {
  about = "Decodes PNG, BMP, and TGA images into RGBA8 pixel buffers.",
  license = "MIT OR Unlicense",
  source = here(),
  outputs = {
    default = described(recipe(builder, { library = library }), { about = "Builds the stb_image decoder module." }),
  },
  development = {
    modules = [builder],
    stores = [store("stb_image", .Read)],
  },
}
