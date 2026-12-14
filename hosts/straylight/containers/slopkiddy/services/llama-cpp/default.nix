{
  config,
  lib,
  ...
}:
let
  cfg = config.services.llama-cpp;
in
{
  options.services.llama-cpp.command = lib.mkOption {
    type = lib.types.str;
    readOnly = true;
    description = "llama-server command for external process managers such as llama-swap; does not require enabling the systemd service.";
  };

  config.services.llama-cpp.command =
    import ../command.nix lib (lib.getExe' cfg.package "llama-server")
      cfg.settings;
}
