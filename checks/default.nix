{
  pkgs,
  packages,
  module,
  overlay,
}:

let
  lib = pkgs.lib;

  # A check for a fact that is known at evaluation time: evaluation fails with
  # `message` when `cond` is false.
  passIf =
    name: message: cond:
    assert lib.assertMsg cond "${name}: ${message}";
    pkgs.runCommand name { } "touch $out";

  evalModule =
    settings:
    (import "${pkgs.path}/nixos/lib/eval-config.nix" {
      system = pkgs.stdenv.hostPlatform.system;
      modules = [
        module
        settings
        { system.stateVersion = lib.trivial.release; }
      ];
    }).config;

  config = evalModule {
    programs.chippy = {
      enable = true;
      boxflinger.enable = true;
      dfn-mounter.enable = true;
      extraLibraryPath = "/etc/chippy/lib";
    };
  };

  # The pre-rename option paths must keep producing the same wiring.
  legacyConfig = evalModule {
    programs.chiplang = {
      enable = true;
      boxflinger.enable = true;
      dfn-mounter.enable = true;
      extraLibraryPath = "/etc/chippy/lib";
    };
  };

  # dfn-mounter brings its own interpreter, so it works without programs.chippy.enable.
  dfnMounterOnlyConfig = evalModule { programs.chippy.dfn-mounter.enable = true; };

  installs =
    config: pkg: builtins.elem pkg.outPath (map (p: p.outPath) config.environment.systemPackages);
in
{
  go-toolchain = passIf "go-toolchain" "Go toolchain selection is wrong" (
    import ./go-toolchain.nix { inherit lib; }
  );

  # Runs without CHIP_LIB_PATH, so it also checks that chippy finds its own
  # standard library, and that `chippy doc` finds the packaged docs.
  chippy-smoke = pkgs.runCommand "chippy-smoke" { } ''
    export HOME="$TMPDIR"
    ${lib.getExe packages.chippy} ${./smoke.chp} | grep -F "Chippy Nix Package Test"

    ${lib.getExe packages.chippy} doc load > doc.txt
    test -s doc.txt
    if grep -F "No document available" doc.txt; then exit 1; fi

    touch $out
  '';

  chippy-boxflinger-load = pkgs.runCommand "chippy-boxflinger-load" { } ''
    export HOME="$TMPDIR"
    export CHIP_LIB_PATH="${packages.chippy-boxflinger}/lib/chippy"
    ${lib.getExe packages.chippy} ${./boxflinger.chp} | grep -F "Boxflinger loaded"
    touch $out
  '';

  # A global-scope `return` in a file found through CHIP_LIB_PATH ends the whole
  # program with that value. Guards the halt branch patch 0002 has to keep.
  chippy-load-halt = pkgs.runCommand "chippy-load-halt" { } ''
    export HOME="$TMPDIR"
    mkdir lib
    echo 'return 3;' > lib/halt.chh
    echo 'load("halt.chh"); load("libprint.chh"); Println("not reached");' > main.chp
    status=0
    CHIP_LIB_PATH="$PWD/lib" ${lib.getExe packages.chippy} main.chp > out.txt || status=$?
    cat out.txt
    test "$status" = 3
    if grep -F "not reached" out.txt; then exit 1; fi
    touch $out
  '';

  chippy-legacy-aliases =
    passIf "chippy-legacy-aliases" "compatibility aliases must resolve to the renamed packages"
      (
        packages.chiplang.outPath == packages.chippy.outPath
        && packages.chiplang-nvim.outPath == packages.chippy-nvim.outPath
        && packages.chiplang-boxflinger.outPath == packages.chippy-boxflinger.outPath
        && packages.boxflinger.outPath == packages.chippy-boxflinger.outPath
      );

  nixos-module =
    passIf "nixos-module" "programs.chippy does not produce the expected system configuration"
      (
        installs config packages.chippy
        && installs config packages.dfn-mounter
        &&
          config.environment.sessionVariables.CHIP_LIB_PATH
          == "${packages.chippy}/lib/chippy:${packages.chippy-boxflinger}/lib/chippy:/etc/chippy/lib"
        && lib.any (lib.hasInfix "services.udisks2.enable is not set") config.warnings
        && installs dfnMounterOnlyConfig packages.dfn-mounter
        && !(installs dfnMounterOnlyConfig packages.chippy)
      );

  nixos-module-renamed-options =
    passIf "nixos-module-renamed-options" "programs.chiplang.* must match programs.chippy.*"
      (
        legacyConfig.environment.sessionVariables == config.environment.sessionVariables
        && installs legacyConfig packages.dfn-mounter
      );

  # A cross package set with the overlay must evaluate and take its build-time
  # tools from the build platform. Evaluation only: nothing is cross-built.
  cross-overlay =
    let
      cross = import pkgs.path {
        localSystem = pkgs.stdenv.hostPlatform.system;
        crossSystem = if pkgs.stdenv.hostPlatform.isAarch64 then "x86_64-linux" else "aarch64-linux";
        overlays = [ overlay ];
      };
      # seq lets a cross evaluation error surface with its own message.
      usesBuildTool =
        tool: pkg:
        builtins.seq pkg.drvPath (builtins.elem tool.outPath (map (p: p.outPath) pkg.nativeBuildInputs));
    in
    passIf "cross-overlay"
      "Chippy packages must evaluate cross with the build platform's tools in nativeBuildInputs"
      (
        # The chippy that runs at build time is the native one.
        cross.buildPackages.chippy.outPath == packages.chippy.outPath
        && usesBuildTool cross.buildPackages.makeBinaryWrapper cross.chippy
        && lib.all (usesBuildTool cross.buildPackages.chippy) [
          cross.depthfinder
          cross.dfn-mounter
          cross.chippy-boxflinger
        ]
      );

  # Build the remaining packages; the checks above already build chippy and
  # chippy-boxflinger.
  inherit (packages) chippy-nvim depthfinder dfn-mounter;
}
