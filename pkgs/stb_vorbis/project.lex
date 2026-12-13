// stb_vorbis: zero-POSIX memory-buffer Ogg Vorbis PCM decoder module.
let
  builder = module(blake3:adb4ae7adace60217041770aa936de871852606c0516740434939f7ff6f04e8a),
  library = module(blake3:6536f8f0a00a9e2095494d9c41cbbdc25222a6788d9358763a0a3dd75aeb5677),
in
lexicon {
  about = "Decodes Ogg Vorbis streams into interleaved 16-bit PCM samples.",
  license = "MIT OR Unlicense",
  source = here(),
  outputs = {
    default = described(recipe(builder, { library = library }), { about = "Builds the stb_vorbis decoder module." }),
  },
  development = {
    modules = [builder],
    stores = [store("stb_vorbis", .Read)],
  },
}
