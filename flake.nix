{
  description = "A catalog of reproducible, sandboxed software libraries published as content-addressed modules";

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.2605";
    git-hooks = {
      url = "https://flakehub.com/f/cachix/git-hooks.nix/0.1";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs: let
    system = "x86_64-linux";
    pkgs = inputs.nixpkgs.legacyPackages.${system};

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

      lexpkgs-test =
        pkgs.runCommand "lexpkgs-test" {
          nativeBuildInputs = [pkgs.odin];
        } ''
          export HOME="$TMPDIR"
          cd ${./.}
          odin test tools/lexpkgs -vet -out:"$TMPDIR/lexpkgs_test"
          touch "$out"
        '';

      lexpkgs-check =
        pkgs.runCommand "lexpkgs-check" {
          nativeBuildInputs = [lexpkgsTool];
        } ''
          cd ${./.}
          lexpkgs check
          touch "$out"
        '';
    };

    devShells.${system}.default = pkgs.mkShell {
      packages =
        [
          pkgs.odin
          pkgs.prek
        ]
        ++ preCommitCheck.enabledPackages;
      inherit (preCommitCheck) shellHook;
    };
  };
}
