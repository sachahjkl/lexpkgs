{
  description = "A catalog of reproducible, sandboxed software libraries published as content-addressed modules";

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.2605";
    git-hooks = {
      url = "https://flakehub.com/f/cachix/git-hooks.nix/0.1";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    formula = {
      url = "github:sachahjkl/formula/v0.4.3";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # The pure-Formula modus tree: thin libc, contract packages, Lex evaluator,
    # lex CLI, clang, lld, and llvm tools (zero Odin).
    modus.url = "github:sachahjkl/modus";
  };

  outputs = inputs: let
    system = "x86_64-linux";
    pkgs = inputs.nixpkgs.legacyPackages.${system};
    inherit (pkgs) lib;

    formulaPkg = inputs.formula.packages.${system}.default;
    lexPkg = inputs.modus.packages.${system}.lex;

    # Tools for compiling C modules, running Formula tests, and linting Lex files.
    cBuildTools = [
      formulaPkg
      lexPkg
      pkgs.llvmPackages_18.clang-unwrapped
      pkgs.llvmPackages.lld
      pkgs.llvmPackages.bintools-unwrapped
      pkgs.zstd
    ];

    # Each package with a recipe is a C package. The flake reads the archive,
    # the hash, the root and the patches of each recipe, so the hash is
    # written in the recipe only.
    cPackages = builtins.filter (name: builtins.pathExists (./pkgs + "/${name}/${name}.recipe")) (builtins.attrNames (lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./pkgs)));
    recipeSource = name: let
      folder = ./pkgs + "/${name}";
      lines = builtins.filter (line: builtins.isString line && line != "" && builtins.substring 0 1 line != "#") (builtins.split "\n" (builtins.readFile (folder + "/${name}.recipe")));
      pairs = builtins.filter (pair: pair != null) (map (line: builtins.match "([a-z_]+): (.*)" line) lines);
      valuesOf = key: map (pair: builtins.elemAt pair 1) (builtins.filter (pair: builtins.head pair == key) pairs);
      single = key: builtins.head (valuesOf key);
    in
      pkgs.stdenvNoCC.mkDerivation {
        name = "${name}-${single "version"}-source";
        src = pkgs.fetchurl {
          url = single "source";
          hash = single "source_hash";
        };
        nativeBuildInputs = lib.optional (single "unpack" == "zip") pkgs.unzip;
        sourceRoot = single "root";
        patches = map (patch: folder + "/${patch}") (valuesOf "patch");
        dontConfigure = true;
        dontBuild = true;
        installPhase = ''
          runHook preInstall
          cp -r . $out
          runHook postInstall
        '';
      };
    sourceVariables = builtins.listToAttrs (map (name: lib.nameValuePair "${lib.toUpper name}_SOURCE" "${recipeSource name}") cPackages);

    # The real data of the tests: a font, an Ogg Vorbis sound, and its decode
    # by libvorbis as signed 16-bit little-endian samples.
    testSound = "${pkgs.sound-theme-freedesktop}/share/sounds/freedesktop/stereo/bell.oga";
    testSoundSamples = pkgs.runCommand "bell-samples" {nativeBuildInputs = [pkgs.vorbis-tools];} ''
      oggdec --quiet --raw --bits=16 --endianness=0 --sign=1 --output=$out ${testSound}
    '';
    testEnvironment =
      sourceVariables
      // {
        MODUS_SOURCE = "${inputs.modus}";
        LEX_BIN = "${lexPkg}/bin/lex";
        LEXPKGS_TEST_FONT = "${pkgs.dejavu_fonts}/share/fonts/truetype/DejaVuSans.ttf";
        LEXPKGS_TEST_SOUND = testSound;
        LEXPKGS_TEST_SOUND_SAMPLES = "${testSoundSamples}";
      };

    preCommitCheck = inputs.git-hooks.lib.${system}.run {
      package = pkgs.prek;
      src = ./.;
      hooks = {
        alejandra.enable = true;
        deadnix.enable = true;
        statix.enable = true;
      };
    };

    lexpkgsTool = pkgs.stdenvNoCC.mkDerivation {
      pname = "lexpkgs-tool";
      version = "0.2.0";
      src = ./.;
      nativeBuildInputs = [formulaPkg];
      buildPhase = ''
        runHook preBuild
        export HOME="$TMPDIR"
        mkdir -p build
        formula --release --out build build tools/lexpkgs/build.fm
        runHook postBuild
      '';
      installPhase = ''
        runHook preInstall
        mkdir -p $out/bin
        cp build/lexpkgs $out/bin/lexpkgs
        chmod 0755 $out/bin/lexpkgs
        runHook postInstall
      '';
    };
  in {
    formatter.${system} = pkgs.alejandra;

    packages.${system} = {
      default = lexpkgsTool;
      lexpkgs = lexpkgsTool;
    };

    checks.${system} = {
      pre-commit = preCommitCheck;

      lexpkgs-tool-test =
        pkgs.runCommand "lexpkgs-tool-test" {
          nativeBuildInputs = [formulaPkg];
        } ''
          export HOME="$TMPDIR"
          cd "$TMPDIR"
          formula check ${./.}/tools/lexpkgs
          formula --release check ${./.}/tools/lexpkgs
          formula test ${./.}/tools/lexpkgs
          formula --release test ${./.}/tools/lexpkgs
          formula check ${./.}/pkgs/modus_sdk
          formula --target modus check ${./.}/pkgs/modus_sdk
          touch "$out"
        '';

      lexpkgs-tests-unit = pkgs.runCommand "lexpkgs-tests-unit" ({
          nativeBuildInputs = [formulaPkg];
        }
        // testEnvironment) ''
        export HOME="$TMPDIR"
        cd ${./.}
        COLS="--collection modus=$MODUS_SOURCE/src/library/modus --collection lex=$MODUS_SOURCE/src/library/lex --collection internal=$MODUS_SOURCE/src/library/internal"
        formula $COLS check tests
        formula --release $COLS check tests
        formula $COLS test tests
        formula --release $COLS test tests
        touch "$out"
      '';

      # The catalog checks, and the evaluation of each Lex declaration by the
      # pure-Formula tools of the pinned modus.
      lexpkgs-check = pkgs.runCommand "lexpkgs-check" ({
          nativeBuildInputs = cBuildTools ++ [lexpkgsTool];
        }
        // testEnvironment) ''
        export HOME="$TMPDIR"
        cp -r ${./.} source
        chmod -R u+w source
        cd source
        lexpkgs check
        touch "$out"
      '';

      # Each C package builds into a module of modus, and its exports run
      # with real data.
      packages-test = pkgs.runCommand "lexpkgs-packages-test" ({
          nativeBuildInputs = cBuildTools ++ [lexpkgsTool];
        }
        // testEnvironment) ''
        export HOME="$TMPDIR"
        cp -r ${./.} source
        chmod -R u+w source
        cd source
        lexpkgs test
        touch "$out"
      '';
    };

    devShells.${system}.default = pkgs.mkShell ({
        packages = cBuildTools ++ [lexpkgsTool pkgs.prek] ++ preCommitCheck.enabledPackages;
        inherit (preCommitCheck) shellHook;
      }
      // testEnvironment);
  };
}
