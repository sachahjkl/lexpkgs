// The catalog of lexpkgs as one project: one output for each package, built
// by the host builder of the catalog of modus.
let
  package_build = (target, path, heap) => {
    source = here(),
    target = target,
    path = path,
    heap = heap,
  },
in
project {
  source = here(),
  outputs = {
    default = recipe(catalog.modules.host, package_build("modus_sdk", "pkgs/modus_sdk", 4 MiB)),
    modus_sdk = recipe(catalog.modules.host, package_build("modus_sdk", "pkgs/modus_sdk", 4 MiB)),
    stb_image = recipe(catalog.modules.host, package_build("stb_image", "pkgs/stb_image", 8 MiB)),
    stb_image_write = recipe(catalog.modules.host, package_build("stb_image_write", "pkgs/stb_image_write", 8 MiB)),
    stb_truetype = recipe(catalog.modules.host, package_build("stb_truetype", "pkgs/stb_truetype", 8 MiB)),
    stb_vorbis = recipe(catalog.modules.host, package_build("stb_vorbis", "pkgs/stb_vorbis", 8 MiB)),
    miniaudio = recipe(catalog.modules.host, package_build("miniaudio", "pkgs/miniaudio", 8 MiB)),
    sqlite = recipe(catalog.modules.host, package_build("sqlite", "pkgs/sqlite", 16 MiB)),
    lua = recipe(catalog.modules.host, package_build("lua", "pkgs/lua", 16 MiB)),
    zstd = recipe(catalog.modules.host, package_build("zstd", "pkgs/zstd", 8 MiB)),
    source = here(),
  },
  development = {
    modules = [catalog.modules.host],
    stores = [store("lexpkgs", .Read, .Write)],
  },
}
