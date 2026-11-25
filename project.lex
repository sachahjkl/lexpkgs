// Top-level lexpkgs modular library catalog declaration.
// Exports all nine zero-POSIX packages for reproducible builds and
// signed publication to cache.modus.systems:5010.
let
  default_package_build = {
    source = here(),
    heap   = 4 MiB,
    posix  = false,
  },
  codec_build   = default_package_build with { heap = 8 MiB },
  engine_build  = default_package_build with { heap = 16 MiB },
  sdk_build     = default_package_build with { target = "modus_sdk" },
  stb_img_build = codec_build with { target = "stb_image", path = "pkgs/stb_image" },
  stb_wr_build  = codec_build with { target = "stb_image_write", path = "pkgs/stb_image_write" },
  stb_ttf_build = codec_build with { target = "stb_truetype", path = "pkgs/stb_truetype" },
  stb_ogg_build = codec_build with { target = "stb_vorbis", path = "pkgs/stb_vorbis" },
  audio_build   = codec_build with { target = "miniaudio", path = "pkgs/miniaudio" },
  sqlite_build  = engine_build with { target = "sqlite", path = "pkgs/sqlite" },
  lua_build     = engine_build with { target = "lua", path = "pkgs/lua" },
  zstd_build    = codec_build with { target = "zstd", path = "pkgs/zstd" },
in
  project {
    source = here(),
    inputs = {
      modus = catalog,
    },
    outputs = {
      default         = recipe(catalog.modules.host, sdk_build),
      modus_sdk       = recipe(catalog.modules.host, sdk_build),
      stb_image       = recipe(catalog.modules.host, stb_img_build),
      stb_image_write = recipe(catalog.modules.host, stb_wr_build),
      stb_truetype    = recipe(catalog.modules.host, stb_ttf_build),
      stb_vorbis      = recipe(catalog.modules.host, stb_ogg_build),
      miniaudio       = recipe(catalog.modules.host, audio_build),
      sqlite          = recipe(catalog.modules.host, sqlite_build),
      lua             = recipe(catalog.modules.host, lua_build),
      zstd            = recipe(catalog.modules.host, zstd_build),
      source          = here(),
    },
    console = {
      modules = [catalog.modules.host],
      stores  = [store("lexpkgs", .read, .write)],
    },
  }
