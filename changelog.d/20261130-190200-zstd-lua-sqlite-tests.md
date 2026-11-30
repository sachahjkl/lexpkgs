type: Added

**zstd, Lua and SQLite modules, and tests with real data.** The glue of zstd, Lua and SQLite now lives in lexpkgs, and `odin run tools/lexpkgs -- test` builds each C package into a modus module and runs it with real images, a real font, a real sound, real frames, scripts and SQL.
