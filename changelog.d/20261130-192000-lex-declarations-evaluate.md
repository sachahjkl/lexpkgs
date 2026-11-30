type: Fixed

**The Lex declarations evaluate in modus.** The root project no longer adds fields with `with`, store rights are `.Read` and `.Write`, each `pins.lex` is in the pins format of modus, and `lexpkgs check` now evaluates each declaration with the pinned modus instead of searching for names in its text. The license of each package moved to its recipe.
