// Pinned upstream metadata and cache publication target for lexpkgs.
{
  cache = {
    endpoint = "cache.modus.systems:5010",
    alpn     = "modus-object-cache",
    format   = "MODTREE2",
  },
  packages = {
    modus_sdk = {
      version = "0.1.0",
      origin  = "first-party",
      license = "MIT",
      posix   = false,
    },
    stb_image = {
      version     = "2.30",
      upstream    = "https://raw.githubusercontent.com/nothings/stb/f58f558c120e9b32c217290b80bad1a0729fbb2c/stb_image.h",
      commit      = "f58f558c120e9b32c217290b80bad1a0729fbb2c",
      license     = "MIT OR Unlicense",
      posix       = false,
    },
    stb_image_write = {
      version     = "1.16",
      upstream    = "https://raw.githubusercontent.com/nothings/stb/f58f558c120e9b32c217290b80bad1a0729fbb2c/stb_image_write.h",
      commit      = "f58f558c120e9b32c217290b80bad1a0729fbb2c",
      license     = "MIT OR Unlicense",
      posix       = false,
    },
    stb_truetype = {
      version     = "1.26",
      upstream    = "https://raw.githubusercontent.com/nothings/stb/f58f558c120e9b32c217290b80bad1a0729fbb2c/stb_truetype.h",
      commit      = "f58f558c120e9b32c217290b80bad1a0729fbb2c",
      license     = "MIT OR Unlicense",
      posix       = false,
    },
    stb_vorbis = {
      version     = "1.22",
      upstream    = "https://raw.githubusercontent.com/nothings/stb/f58f558c120e9b32c217290b80bad1a0729fbb2c/stb_vorbis.c",
      commit      = "f58f558c120e9b32c217290b80bad1a0729fbb2c",
      license     = "MIT OR Unlicense",
      posix       = false,
    },
    miniaudio = {
      version     = "0.11.21",
      upstream    = "https://raw.githubusercontent.com/mackron/miniaudio/4a5b74bef029b3592c54b6048650ee5f972c1a48/miniaudio.h",
      commit      = "4a5b74bef029b3592c54b6048650ee5f972c1a48",
      license     = "MIT-0 OR Unlicense",
      posix       = false,
    },
    sqlite = {
      version     = "3.54.1",
      upstream    = "https://dev-www.libreoffice.org/src/sqlite-amalgamation-3540100.zip",
      source_hash = "sha256-CpyONDUtrUYAaqgoNtU4O/+dxryc5aYFU8Baow5q0fk=",
      license     = "blessing",
      posix       = false,
    },
    lua = {
      version     = "5.4.7",
      upstream    = "https://www.lua.org/ftp/lua-5.4.7.tar.gz",
      source_hash = "sha256-n79eKO+GxphY9tPTTszDLpEcGii0Eg/z6EqqcM+/HjA=",
      license     = "MIT",
      posix       = false,
    },
    zstd = {
      version     = "1.5.7",
      upstream    = "https://dev-www.libreoffice.org/src/zstd-1.5.7.tar.gz",
      source_hash = "sha256-6zPlH0mhXgI5UM14Jcp0pKK0Pbg1SCWsJPwbfuCeb6M=",
      license     = "BSD-3-Clause",
      posix       = false,
    },
  },
}
