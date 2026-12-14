// zstd: zero-POSIX Zstandard 1.5.7 frame compressor and decompressor module.
let
  builder = module(blake3:df8721ad6a8f045399b2c964bebd7e156940d5965aebc3a923ce44c9a6b8dc8b),
  compiler = module(blake3:0b78d7667d93284aea9fbd9951daab0192e56083718a7e0de666993a314b863a),
  sources = module(blake3:98a8ea0f7e390994fc7ee5eadef32b8adce16f87ab90e913a5858c94add74f7f),
in
lexicon {
  about = "Compresses and decompresses Zstandard frames with checksum verification.",
  license = "BSD-3-Clause",
  source = here(),
  outputs = {
    default = described(recipe(builder, { compiler = compiler, sources = sources }), { about = "Builds the Zstandard compression module." }),
  },
  development = {
    modules = [builder],
    stores = [store("zstd", .Read)],
  },
}
