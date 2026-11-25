// miniaudio: zero-POSIX pure DSP mixer and resampler for modus audio rings.
let
  default_build = {
    source  = here(),
    target  = "miniaudio",
    defines = [
      "MA_NO_DEVICE_IO",
      "MA_NO_THREADING",
      "MA_NO_STDIO",
      "MA_NO_RUNTIME_LINKING",
      "MA_NO_ENCODING",
      "MA_NO_RESOURCE_MANAGER",
      "MA_NO_ENGINE",
    ],
    heap = 8 MiB,
  },
  release_build = default_build with { heap = 16 MiB },
in
  project {
    source = here(),
    inputs = {
      modus = catalog,
    },
    outputs = {
      default = recipe(catalog.modules.host, release_build),
      source  = here(),
    },
    console = {
      modules = [catalog.modules.host],
      stores  = [store("miniaudio", .read)],
    },
  }
