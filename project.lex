let
  builder = module(blake3:adb4ae7adace60217041770aa936de871852606c0516740434939f7ff6f04e8a),
  source_builder = module(blake3:df8721ad6a8f045399b2c964bebd7e156940d5965aebc3a923ce44c9a6b8dc8b),
  compiler = module(blake3:0b78d7667d93284aea9fbd9951daab0192e56083718a7e0de666993a314b863a),
  compile = (sources) => recipe(source_builder, { compiler = compiler, sources = module(sources) }),
  package = (library) => recipe(builder, { library = module(library) }),
in
lexicon {
  about = "Provides reproducible, sandboxed software libraries as content-addressed modules.",
  license = "MIT",
  source = here(),
  outputs = {
    default = described(package(blake3:e4ea22affb4a5ffda599231098058a9d04f9022846a973ce1bf2dba8405bf467), { about = "Builds the modus_sdk helper module." }),
    modus_sdk = described(package(blake3:e4ea22affb4a5ffda599231098058a9d04f9022846a973ce1bf2dba8405bf467), { about = "Builds the modus_sdk helper module." }),
    stb_dxt = described(compile(blake3:14b69d3c5510cc9a5d71b4402d6cf2322581301b3f065cc0bd064520565abdf9), { about = "Builds the stb_dxt encoder module." }),
    stb_image = described(compile(blake3:197ab96e4f2b72ff0dd5dc52c1efbe41a8e7f56deb9870dc274e30374bab8535), { about = "Builds the stb_image decoder module." }),
    stb_image_write = described(compile(blake3:9071111d8b1abec0948335f8dda693d8883ba50441d5999fd5220825cec061bb), { about = "Builds the stb_image_write encoder module." }),
    stb_truetype = described(compile(blake3:a62e6cf1e912b00c37ea97ad3752a7d2d4578b8aced78ad63f2f98092099efae), { about = "Builds the stb_truetype rasterizer module." }),
    stb_vorbis = described(compile(blake3:f8946dade70d30d59f26a8164ef0084da97d5f79389b4405d216f1b59d4958f4), { about = "Builds the stb_vorbis audio decoder module." }),
    miniaudio = described(compile(blake3:74f88e50189bc0597b6f9a9bff44d60d4add280b4d94e46c118b4a058b890dd0), { about = "Builds the miniaudio resampler and mixer module." }),
    sqlite = described(compile(blake3:238969df2460d496c526aac273e36ca20926887f70ffb60a95240a7a3dba97ef), { about = "Builds the SQLite relational database module." }),
    lua = described(compile(blake3:9e9e62947917aa9f112dfffb3e4a9c38fbec983e437119942670b39d5ff2930a), { about = "Builds the sandboxed Lua scripting module." }),
    zstd = described(compile(blake3:98a8ea0f7e390994fc7ee5eadef32b8adce16f87ab90e913a5858c94add74f7f), { about = "Builds the Zstandard compression module." }),
  },
  development = {
    modules = [builder, source_builder],
    stores = [store("lexpkgs", .Read | .Write)],
  },
}
