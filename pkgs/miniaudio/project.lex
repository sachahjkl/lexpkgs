// miniaudio: the resampler and the mixer of miniaudio for modus audio rings.
let
  default_build = {
    source = here(),
    target = "miniaudio",
    heap = 8 MiB,
  },
  release_build = default_build with { heap = 16 MiB },
in
lexicon {
  about = "Resamples and mixes interleaved 16-bit PCM audio buffers.",
  license = "MIT-0 OR Unlicense",
  source = here(),
  outputs = {
    default = described(recipe(modus.catalog.modules.host, release_build), { about = "Builds the miniaudio module." }),
  },
  development = {
    modules = [modus.catalog.modules.host],
    stores = [store("miniaudio", .Read)],
  },
}
