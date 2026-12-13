// sqlite: zero-POSIX SQLite 3.54.1 store-backed VFS module (SQLITE_OS_OTHER=1).
let
  builder = module(blake3:adb4ae7adace60217041770aa936de871852606c0516740434939f7ff6f04e8a),
  library = module(blake3:db92a1ff52881af850e01f1b16fbe7ef3f1c98e32471b9116fd8e1a7d87f060d),
in
lexicon {
  about = "Provides a store-backed relational database engine with dirty-range tracking.",
  license = "blessing",
  source = here(),
  outputs = {
    default = described(recipe(builder, { library = library }), { about = "Builds the SQLite module." }),
  },
  development = {
    modules = [builder],
    stores = [store("sqlite", .Read)],
  },
}
