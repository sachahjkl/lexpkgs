// The catalog of lexpkgs as one lexicon: one output for each package, built
// by the host builder of the catalog of modus.
let
  package_build = (target, path, heap) => {
    source = here(),
    target = target,
    path = path,
    heap = heap,
  },
in
lexicon {
  about = "Provides reproducible, sandboxed software libraries as content-addressed modules.",
  license = "MIT",
  source = here(),
  outputs = {
    default = described(recipe(modus.catalog.modules.host, package_build("modus_sdk", "pkgs/modus_sdk", 4 MiB)), { about = "Builds the modus_sdk helper module." }),
    modus_sdk = described(recipe(modus.catalog.modules.host, package_build("modus_sdk", "pkgs/modus_sdk", 4 MiB)), { about = "Builds the modus_sdk helper module." }),
    stb_dxt = described(recipe(modus.catalog.modules.host, package_build("stb_dxt", "pkgs/stb_dxt", 8 MiB)), { about = "Builds the stb_dxt encoder module." }),
    stb_image = described(recipe(modus.catalog.modules.host, package_build("stb_image", "pkgs/stb_image", 8 MiB)), { about = "Builds the stb_image decoder module." }),
    stb_image_write = described(recipe(modus.catalog.modules.host, package_build("stb_image_write", "pkgs/stb_image_write", 8 MiB)), { about = "Builds the stb_image_write encoder module." }),
    stb_truetype = described(recipe(modus.catalog.modules.host, package_build("stb_truetype", "pkgs/stb_truetype", 8 MiB)), { about = "Builds the stb_truetype rasterizer module." }),
    stb_vorbis = described(recipe(modus.catalog.modules.host, package_build("stb_vorbis", "pkgs/stb_vorbis", 8 MiB)), { about = "Builds the stb_vorbis audio decoder module." }),
    miniaudio = described(recipe(modus.catalog.modules.host, package_build("miniaudio", "pkgs/miniaudio", 8 MiB)), { about = "Builds the miniaudio resampler and mixer module." }),
    sqlite = described(recipe(modus.catalog.modules.host, package_build("sqlite", "pkgs/sqlite", 16 MiB)), { about = "Builds the SQLite relational database module." }),
    lua = described(recipe(modus.catalog.modules.host, package_build("lua", "pkgs/lua", 16 MiB)), { about = "Builds the sandboxed Lua scripting module." }),
    zstd = described(recipe(modus.catalog.modules.host, package_build("zstd", "pkgs/zstd", 8 MiB)), { about = "Builds the Zstandard compression module." }),
  },
  development = {
    modules = [modus.catalog.modules.host],
    stores = [store("lexpkgs", .Read | .Write)],
  },
}
