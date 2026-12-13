// zstd: zero-POSIX Zstandard 1.5.7 frame compressor and decompressor module.
let
  builder = module(blake3:adb4ae7adace60217041770aa936de871852606c0516740434939f7ff6f04e8a),
  library = module(blake3:fdbcbce4eb7a9da8d695ea8bd9272ebc76cc907ffc915c7997aef3d03c2e14d7),
in
lexicon {
  about = "Compresses and decompresses Zstandard frames with checksum verification.",
  license = "BSD-3-Clause",
  source = here(),
  outputs = {
    default = described(recipe(builder, { library = library }), { about = "Builds the Zstandard compression module." }),
  },
  development = {
    modules = [builder],
    stores = [store("zstd", .Read)],
  },
}
