flake:
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.chippy;
  flakePackages = flake.packages.${pkgs.stdenv.hostPlatform.system};

  # programs.chiplang.* was renamed to programs.chippy.*. Keep the old paths
  # working (with a deprecation warning) so existing configurations still eval.
  renamed =
    option:
    lib.mkRenamedOptionModule (lib.splitString "." "programs.chiplang.${option}") (
      lib.splitString "." "programs.chippy.${option}"
    );
in
{
  imports = map renamed [
    "enable"
    "package"
    "extraLibraryPath"
    "boxflinger.enable"
    "boxflinger.package"
    "dfn-mounter.enable"
    "dfn-mounter.package"
  ];

  options.programs.chippy = {
    enable = lib.mkEnableOption "Chippy scripting language";

    package = lib.mkOption {
      type = lib.types.package;
      default = flakePackages.chippy;
      defaultText = lib.literalExpression "chippy-nix.packages.\${pkgs.system}.chippy";
      description = "Chippy package to install.";
    };

    extraLibraryPath = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/etc/chippy/lib";
      description = "Extra library search path appended to `CHIP_LIB_PATH`.";
    };

    boxflinger = {
      enable = lib.mkEnableOption "the Boxflinger terminal UI library for Chippy (requires `programs.chippy.enable`)";

      package = lib.mkOption {
        type = lib.types.package;
        default = flakePackages.chippy-boxflinger;
        defaultText = lib.literalExpression "chippy-nix.packages.\${pkgs.system}.chippy-boxflinger";
        description = "Boxflinger package to add to the Chippy library search path.";
      };
    };

    dfn-mounter = {
      enable = lib.mkEnableOption "the dfn-mounter TUI disk mounter";

      package = lib.mkOption {
        type = lib.types.package;
        default = flakePackages.dfn-mounter;
        defaultText = lib.literalExpression "chippy-nix.packages.\${pkgs.system}.dfn-mounter";
        description = ''
          dfn-mounter package to install. Requires the udisks2 daemon
          (`services.udisks2.enable`) at runtime.
        '';
      };
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      environment.systemPackages = [ cfg.package ];
      environment.sessionVariables.CHIP_LIB_PATH = lib.concatStringsSep ":" (
        [ "${cfg.package}/lib/chippy" ]
        ++ lib.optional cfg.boxflinger.enable "${cfg.boxflinger.package}/lib/chippy"
        ++ lib.optional (cfg.extraLibraryPath != null) cfg.extraLibraryPath
      );
    })

    {
      warnings = lib.optional (cfg.boxflinger.enable && !cfg.enable) ''
        programs.chippy.boxflinger.enable has no effect without programs.chippy.enable = true;
      '';
    }

    # dfn-mounter is a standalone program with its own interpreter, so it does
    # not need programs.chippy.enable.
    (lib.mkIf cfg.dfn-mounter.enable {
      environment.systemPackages = [ cfg.dfn-mounter.package ];

      # dfn-mounter shells out to udisksctl, which needs the udisks2 D-Bus
      # daemon running on the host.
      warnings = lib.optional (!config.services.udisks2.enable) ''
        programs.chippy.dfn-mounter is enabled but services.udisks2.enable is not set.
        dfn-mounter needs the udisks2 daemon at runtime to mount, unmount,
        unlock, and power off devices. Set services.udisks2.enable = true;
      '';
    })
  ];
}
