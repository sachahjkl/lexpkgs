// stb_vorbis: zero-POSIX memory-buffer Ogg Vorbis PCM decoder module.
let
  default_build = {
    source = here(),
    target = "stb_vorbis",
    heap = 8 MiB,
  },
  release_build = default_build with { heap = 16 MiB },
in
lexicon {
  about = "Decodes Ogg Vorbis streams into interleaved 16-bit PCM samples.",
  license = "MIT OR Unlicense",
  source = here(),
  outputs = {
    default = described(recipe(modus.catalog.modules.host, release_build), { about = "Builds the stb_vorbis decoder module." }),
  },
  development = {
    modules = [modus.catalog.modules.host],
    stores = [store("stb_vorbis", .Read)],
  },
}
