// sqlite: zero-POSIX SQLite 3.54.1 store-backed VFS module (SQLITE_OS_OTHER=1).
let
  builder = module(blake3:df8721ad6a8f045399b2c964bebd7e156940d5965aebc3a923ce44c9a6b8dc8b),
  compiler = module(blake3:0b78d7667d93284aea9fbd9951daab0192e56083718a7e0de666993a314b863a),
  sources = module(blake3:238969df2460d496c526aac273e36ca20926887f70ffb60a95240a7a3dba97ef),
in
lexicon {
  about = "Provides a store-backed relational database engine with dirty-range tracking.",
  license = "blessing",
  source = here(),
  outputs = {
    default = described(recipe(builder, { compiler = compiler, sources = sources }), { about = "Builds the SQLite module." }),
  },
  development = {
    modules = [builder],
    stores = [store("sqlite", .Read)],
  },
}
