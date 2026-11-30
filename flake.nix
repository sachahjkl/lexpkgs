{
  description = "A catalog of reproducible, sandboxed software libraries published as content-addressed modules";

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.2605";
    git-hooks = {
      url = "https://flakehub.com/f/cachix/git-hooks.nix/0.1";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # The compiler, the thin libc, the contract headers and the converter of
    # modules of modus. It keeps its own nixpkgs: a module of lexpkgs comes
    # from the exact toolchain that builds the modules of modus.
    modus.url = "github:sachahjkl/modus";
  };

  outputs = inputs: let
    system = "x86_64-linux";
    pkgs = inputs.nixpkgs.legacyPackages.${system};
    inherit (pkgs) lib;

    # The tools of a module build of modus: its Odin, clang, lld, llvm and
    # the binary of the modus tool.
    modusShell = inputs.modus.devShells.${system}.release;
    modusTool = inputs.modus.packages.${system}.modustool;

    # The C headers of the contract packages of modus (src/md/c_packages.md).
    # The tool runs from the root of the repository of modus.
    contractHeaders = pkgs.runCommand "modus-c-headers" {} ''
      cd ${inputs.modus}
      ${modusTool}/bin/modustool c-headers $out
    '';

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
        MODUS_C_HEADERS = "${contractHeaders}";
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
      version = "0.1.0";
      src = ./.;
      nativeBuildInputs = [pkgs.odin];
      buildPhase = ''
        export HOME="$TMPDIR"
        odin build tools/lexpkgs -vet -out:lexpkgs
      '';
      installPhase = ''
        mkdir -p $out/bin
        cp lexpkgs $out/bin/lexpkgs
      '';
    };
  in {
    packages.${system} = {
      default = lexpkgsTool;
      lexpkgs = lexpkgsTool;
    };

    checks.${system} = {
      pre-commit = preCommitCheck;

      lexpkgs-tool-test =
        pkgs.runCommand "lexpkgs-tool-test" {
          nativeBuildInputs = [pkgs.odin];
        } ''
          export HOME="$TMPDIR"
          cd ${./.}
          odin test tools/lexpkgs -vet -out:"$TMPDIR/lexpkgs_test"
          touch "$out"
        '';

      # The catalog checks, and the evaluation of each Lex declaration by the
      # tools of the pinned modus.
      lexpkgs-check = pkgs.runCommand "lexpkgs-check" ({
          nativeBuildInputs = modusShell.nativeBuildInputs ++ [lexpkgsTool];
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
          nativeBuildInputs = modusShell.nativeBuildInputs ++ [lexpkgsTool pkgs.zstd];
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
        inputsFrom = [modusShell];
        packages = [pkgs.prek pkgs.zstd] ++ preCommitCheck.enabledPackages;
        inherit (preCommitCheck) shellHook;
      }
      // testEnvironment);
  };
}
