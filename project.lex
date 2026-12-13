let
  builder = module(blake3:adb4ae7adace60217041770aa936de871852606c0516740434939f7ff6f04e8a),
  package = (library) => recipe(builder, { library = module(library) }),
in
lexicon {
  about = "Provides reproducible, sandboxed software libraries as content-addressed modules.",
  license = "MIT",
  source = here(),
  outputs = {
    default = described(package(blake3:e4ea22affb4a5ffda599231098058a9d04f9022846a973ce1bf2dba8405bf467), { about = "Builds the modus_sdk helper module." }),
    modus_sdk = described(package(blake3:e4ea22affb4a5ffda599231098058a9d04f9022846a973ce1bf2dba8405bf467), { about = "Builds the modus_sdk helper module." }),
    stb_dxt = described(package(blake3:741083d041aac6e00613bf97e5715e5d28591cc61b8a6aeb7e0d0aba0666c86b), { about = "Builds the stb_dxt encoder module." }),
    stb_image = described(package(blake3:834cf3b3363666fbf1f0cb50bd7398352e08fc3f27f35814314f2ac79de9fd80), { about = "Builds the stb_image decoder module." }),
    stb_image_write = described(package(blake3:4bd4cc90cb3a14e46e8e24e3f1fb7039d34e0a58ecc75843cd61d35dfd45d3b7), { about = "Builds the stb_image_write encoder module." }),
    stb_truetype = described(package(blake3:d90ed3d32db3c2d343d0b5a2b3ffa5f5be71d961b20713e96555481b11accf29), { about = "Builds the stb_truetype rasterizer module." }),
    stb_vorbis = described(package(blake3:6536f8f0a00a9e2095494d9c41cbbdc25222a6788d9358763a0a3dd75aeb5677), { about = "Builds the stb_vorbis audio decoder module." }),
    miniaudio = described(package(blake3:78c6720c21899e3298632219000580250fa1de584d453099bb24fad57727763c), { about = "Builds the miniaudio resampler and mixer module." }),
    sqlite = described(package(blake3:db92a1ff52881af850e01f1b16fbe7ef3f1c98e32471b9116fd8e1a7d87f060d), { about = "Builds the SQLite relational database module." }),
    lua = described(package(blake3:f58df602d05d2e87233d62a3be25af299e8b081ed3f8f834c747827474b899d1), { about = "Builds the sandboxed Lua scripting module." }),
    zstd = described(package(blake3:fdbcbce4eb7a9da8d695ea8bd9272ebc76cc907ffc915c7997aef3d03c2e14d7), { about = "Builds the Zstandard compression module." }),
  },
  development = {
    modules = [builder],
    stores = [store("lexpkgs", .Read | .Write)],
  },
}
