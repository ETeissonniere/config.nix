{
  config,
  lib,
  pkgs,
  ...
}:
let
  connect = pkgs.writeShellApplication {
    name = "linux-builder-connect";
    runtimeInputs = [ pkgs.socat ];
    runtimeEnv.STARTUP_TIMEOUT = "120";
    text = builtins.readFile ./connect.sh;
  };
in
{
  config = lib.mkIf config.nix.linux-builder.enable {
    nix.linux-builder = {
      ephemeral = true;
      config.imports = [ (import ./guest.nix { idleTimeout = 180; }) ];
    };
    environment.etc."ssh/ssh_config.d/100-linux-builder.conf".text = lib.mkAfter ''
      ProxyCommand ${lib.getExe connect}
    '';
    launchd.daemons.linux-builder.serviceConfig = {
      RunAtLoad = lib.mkForce false;
      KeepAlive = lib.mkForce false;
    };
  };
}
