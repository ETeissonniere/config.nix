{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.stable-diffusion-cpp;
in
{
  options.services.stable-diffusion-cpp = {
    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.stable-diffusion-cpp.override { cudaSupport = true; };
      description = "The stable-diffusion.cpp package to use.";
    };
    settings = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.oneOf [
          lib.types.bool
          lib.types.int
          lib.types.float
          lib.types.str
          lib.types.path
        ]
      );
      default = { };
      description = "CLI flags passed to sd-server.";
    };
    command = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      description = "sd-server command for external process managers such as llama-swap; does not require enabling a systemd service.";
    };
  };

  config.services.stable-diffusion-cpp.command = lib.escapeShellArgs (
    [ (lib.getExe' cfg.package "sd-server") ]
    ++ (lib.cli.toCommandLine (name: {
      option =
        if lib.hasPrefix "-" name then
          name
        else if builtins.stringLength name > 1 then
          "--${name}"
        else
          "-${name}";
      sep = null;
      explicitBool = false;
      formatArg = lib.generators.mkValueStringDefault { };
    }) cfg.settings)
  );
}
