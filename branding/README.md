# branding

The marks of lexpkgs. The modus tool generates each file of this folder; do not edit them by hand. To make them again, run in the repository of modus:

```
nix develop -c modustool mark --mark lexpkgs_crates
nix develop -c modustool mark --mark lexpkgs_heron_with_crate
```

Then copy the files here.

| Files | Use |
|---|---|
| `lexpkgs_crates_transparent.png`, `lexpkgs_crates_light_transparent.png` | The main mark on a dark page and on a light page: the header of `README.md` |
| `lexpkgs_crates.png`, `lexpkgs_crates_light.png` | The main mark on its own dark or light background |
| `lexpkgs_crates_24.png`, `_24_light.png`, `_48.png`, `_96.png`, `_192.png`, `_768.png` | The main mark at fixed sizes: icons |
| `lexpkgs_crates.svg` | The main mark as a vector |
| `lexpkgs_heron_with_crate*` | The secondary mark, in the same forms: only where a page says that lexpkgs comes from modus. Never the icon |
