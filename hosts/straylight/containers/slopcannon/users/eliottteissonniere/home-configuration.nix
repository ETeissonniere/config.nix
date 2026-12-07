{ config, inputs, ... }:
let
  # On disk, never backed up, and cleared on every container restart.
  cache = "/var/tmp/${config.home.username}";
  cacheVariables = {
    XDG_CACHE_HOME = "${cache}/cache";
    CARGO_HOME = "${cache}/cargo";
    CUDA_CACHE_PATH = "${cache}/cache/nv";
    KANI_HOME = "${cache}/kani";
  };
in
{
  imports = [ inputs.self.homeModules.profiles.coding ];
  home.persistence.directories = [ ".config" ];
  home.sessionVariables = cacheVariables;
  systemd.user.sessionVariables = cacheVariables;
  systemd.user.tmpfiles.rules = [ "d ${cache} 0700 - - -" ];
  services.t3-remote-control.enable = true;
  home.stateVersion = "26.05";
}
