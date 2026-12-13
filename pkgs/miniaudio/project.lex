// miniaudio: the resampler and the mixer of miniaudio for modus audio rings.
let
  builder = module(blake3:adb4ae7adace60217041770aa936de871852606c0516740434939f7ff6f04e8a),
  library = module(blake3:78c6720c21899e3298632219000580250fa1de584d453099bb24fad57727763c),
in
lexicon {
  about = "Resamples and mixes interleaved 16-bit PCM audio buffers.",
  license = "MIT-0 OR Unlicense",
  source = here(),
  outputs = {
    default = described(recipe(builder, { library = library }), { about = "Builds the miniaudio module." }),
  },
  development = {
    modules = [builder],
    stores = [store("miniaudio", .Read)],
  },
}
