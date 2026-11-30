// The license of each package and the cache publication target of lexpkgs.
// The version and the hash of each upstream source are in the recipe of its
// package only (src/md/c_packages.md).
{
  cache = {
    endpoint = "cache.modus.systems:5010",
    alpn = "modus-object-cache",
    format = "MODTREE2",
  },
  packages = {
    modus_sdk = {
      version = "0.1.0",
      origin = "first-party",
      license = "MIT",
      posix = false,
    },
    stb_image = {
      license = "MIT OR Unlicense",
      posix = false,
    },
    stb_image_write = {
      license = "MIT OR Unlicense",
      posix = false,
    },
    stb_truetype = {
      license = "MIT OR Unlicense",
      posix = false,
    },
    stb_vorbis = {
      license = "MIT OR Unlicense",
      posix = false,
    },
    miniaudio = {
      license = "MIT-0 OR Unlicense",
      posix = false,
    },
    sqlite = {
      license = "blessing",
      posix = false,
    },
    lua = {
      license = "MIT",
      posix = false,
    },
    zstd = {
      license = "BSD-3-Clause",
      posix = false,
    },
  },
}
