// stb_image: zero-POSIX memory-buffer RGBA image decoder module.
let
  builder = module(blake3:df8721ad6a8f045399b2c964bebd7e156940d5965aebc3a923ce44c9a6b8dc8b),
  compiler = module(blake3:0b78d7667d93284aea9fbd9951daab0192e56083718a7e0de666993a314b863a),
  sources = module(blake3:197ab96e4f2b72ff0dd5dc52c1efbe41a8e7f56deb9870dc274e30374bab8535),
in
lexicon {
  about = "Decodes PNG, BMP, and TGA images into RGBA8 pixel buffers.",
  license = "MIT OR Unlicense",
  source = here(),
  outputs = {
    default = described(recipe(builder, { compiler = compiler, sources = sources }), { about = "Builds the stb_image decoder module." }),
  },
  development = {
    modules = [builder],
    stores = [store("stb_image", .Read)],
  },
}
