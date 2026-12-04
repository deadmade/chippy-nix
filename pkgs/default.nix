# The overlay that defines every package in this flake. Packages refer to each
# other through `final`, so overriding e.g. `chippy` in a later overlay also
# reaches everything built with it.
inputs: final: prev:

let
  lib = final.lib;

  # Versions come from the release tag each input is locked to (`V-1.2.3` -> `1.2.3`).
  # An input pinned to a branch or commit instead gets `0-unstable-<rev>`.
  lock = lib.importJSON ../flake.lock;
  versionOf =
    input:
    let
      node = lock.nodes.${input};
      tagVersion = builtins.match "refs/tags/[Vv]?-?(.+)" (node.original.ref or "");
    in
    if tagVersion != null then
      builtins.head tagVersion
    else
      "0-unstable-${builtins.substring 0 7 node.locked.rev}";

  # Builds a Chippy program with `chippy combine` and wraps the combined script
  # so it runs as `bin/<meta.mainProgram>`.
  mkChippyApp =
    {
      pname,
      version,
      src,
      meta,
      postPatch ? "",
    }:
    let
      program = meta.mainProgram;
      script = "$out/libexec/${pname}/${program}.chp";
    in
    final.stdenv.mkDerivation {
      inherit
        pname
        version
        src
        meta
        postPatch
        ;
      # buildPackages: the overlay's `final` isn't spliced, so cross builds need the build-platform tools named.
      nativeBuildInputs = [
        final.buildPackages.chippy
        final.buildPackages.makeWrapper
      ];
      buildPhase = ''
        runHook preBuild
        mkdir -p out
        chippy combine
        runHook postBuild
      '';
      installPhase = ''
        runHook preInstall
        install -Dm644 out/${program} ${script}
        makeWrapper ${lib.getExe final.chippy} $out/bin/${program} --add-flags ${script}
        runHook postInstall
      '';
    };
in
{
  chippy =
    let
      src = inputs.chippy-src;
      go = import ./go-toolchain.nix {
        pkgs = final.buildPackages;
        goMod = builtins.readFile (src + "/go.mod");
      };
    in
    (final.buildGoModule.override { inherit go; }) {
      pname = "chippy";
      version = versionOf "chippy-src";
      inherit src;

      # Make load() and `chippy combine` search CHIP_LIB_PATH. Upstream only
      # looks relative to the current directory.
      patches = [
        ../patches/0001-add-path-resolver-utility.patch
        ../patches/0002-patch-load-function-for-CHIP_LIB_PATH.patch
        ../patches/0003-patch-combine-command-for-CHIP_LIB_PATH.patch
      ];

      # `chippy doc` reads from a hard-coded /usr/share/doc/chippy. Point it at
      # this package instead.
      postPatch = ''
        substituteInPlace internal/constants/doc.go \
          --replace-fail '"/usr/share/doc/chippy"' "\"$out/share/doc/chippy\""
      '';

      vendorHash = "sha256-ahScY7vHz6ArYu6tPybQBw8i53mRfaKzJpvMxNFm2DE=";
      proxyVendor = true;
      excludedPackages = [
        "thirdparty/uax29/internal/gen"
        "thirdparty/runewidth/script"
      ];
      subPackages = [ "cmd/chippy" ];

      nativeBuildInputs = [ final.buildPackages.makeBinaryWrapper ];

      # Install the standard library and docs. The wrapper puts the standard
      # library at the end of CHIP_LIB_PATH, so user paths still win.
      postInstall = ''
        install -Dm644 -t $out/lib/chippy lib/*.chh
        install -Dm644 -t $out/share/doc/chippy doc/*.chpdoc
        wrapProgram $out/bin/chippy --suffix CHIP_LIB_PATH : $out/lib/chippy
      '';

      meta = {
        description = "Chippy (Chipmunk language) interpreter with standard library and docs";
        longDescription = ''
          Chippy is an interpreted scripting/programming language written in Go.
          It focuses on a small, modular, understandable runtime for scripting and
          tooling that would be awkward to build and maintain in shell.
        '';
        homepage = "https://codeberg.org/ideumi/chippy";
        license = lib.licenses.bsd2;
        mainProgram = "chippy";
        platforms = lib.platforms.linux;
      };
    };

  chippy-nvim = final.vimUtils.buildVimPlugin {
    pname = "chippy-nvim";
    version = versionOf "chippy-src";
    # Already laid out as a Vim runtime directory (syntax/, ftdetect/).
    src = "${inputs.chippy-src}/ide/vim";

    meta = {
      description = "Vim and Neovim syntax highlighting for Chippy";
      homepage = "https://codeberg.org/ideumi/chippy";
      license = lib.licenses.bsd2;
      platforms = lib.platforms.all;
    };
  };

  chippy-boxflinger = final.stdenv.mkDerivation {
    pname = "chippy-boxflinger";
    version = versionOf "boxflinger";
    src = inputs.boxflinger;

    nativeBuildInputs = [ final.buildPackages.chippy ];

    buildPhase = ''
      runHook preBuild
      mkdir -p out
      chippy combine
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      install -Dm644 -t $out/lib/chippy out/libboxflinger.chh
      runHook postInstall
    '';

    meta = {
      description = "Boxflinger terminal UI library for Chippy";
      longDescription = ''
        Boxflinger provides terminal UI widgets and drawing primitives for Chippy,
        including text input, menus, lists, radio buttons, checkboxes, sliders,
        progress bars, and layout management.
      '';
      homepage = "https://codeberg.org/ideumi/boxflinger";
      license = lib.licenses.bsd2;
      platforms = lib.platforms.linux;
    };
  };

  depthfinder = mkChippyApp {
    pname = "depthfinder";
    version = versionOf "depthfinder-src";
    src = inputs.depthfinder-src;

    meta = {
      description = "Terminal-based file manager written in Chippy";
      longDescription = ''
        depthfinder (dfn) is a two-panel terminal file manager with zero-config
        design. Supports copy, cut, paste, delete, rename, bulk rename, multi-select,
        interactive search/sort, color-coded file types, and customisable file
        associations.
      '';
      homepage = "https://codeberg.org/ideumi/depthfinder";
      license = lib.licenses.bsd2;
      mainProgram = "dfn";
      platforms = lib.platforms.linux;
    };
  };

  dfn-mounter = mkChippyApp {
    pname = "dfn-mounter";
    version = versionOf "dfn-mounter-src";
    src = inputs.dfn-mounter-src;

    # dfn-mounter calls lsblk and udisksctl through hard-coded /usr/bin paths.
    # Point them at the Nix store so it works outside FHS distros. udisksctl
    # still needs the udisks2 D-Bus daemon on the host
    # (services.udisks2.enable = true).
    postPatch = ''
      substituteInPlace src/constants.chh \
        --replace-fail '/usr/bin/lsblk' '${lib.getExe' final.util-linux "lsblk"}' \
        --replace-fail '/usr/bin/udisksctl' '${lib.getExe' final.udisks2 "udisksctl"}'
    '';

    meta = {
      description = "Boxflinger-based TUI disk mounter for Linux";
      longDescription = ''
        dfn-mounter is a fast, minimalist terminal disk mounter for Linux, built
        with Boxflinger and designed for parallel use with depthfinder. Provides a
        device/partition overview, mount/unmount, LUKS unlocking, LVM support, and
        device eject/power-off.
      '';
      homepage = "https://codeberg.org/ideumi/dfn-mounter";
      license = lib.licenses.bsd2;
      mainProgram = "dfn-mounter";
      platforms = lib.platforms.linux;
    };
  };

  # Compatibility aliases for the pre-rename attribute names.
  chiplang = final.chippy;
  chiplang-nvim = final.chippy-nvim;
  chiplang-boxflinger = final.chippy-boxflinger;
  boxflinger = final.chippy-boxflinger;
}
