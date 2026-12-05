{ config, inputs, ... }:
let
  # Home is not persisted, so caches would otherwise fill the RAM-backed root.
  cacheVariables = {
    XDG_CACHE_HOME = "/var/tmp/${config.home.username}/cache";
    CARGO_HOME = "/var/tmp/${config.home.username}/cargo";
    CUDA_CACHE_PATH = "/var/tmp/${config.home.username}/cache/nv";
    KANI_HOME = "/var/tmp/${config.home.username}/kani";
  };
in
{
  imports = [ inputs.self.homeModules.profiles.coding ];
  home.sessionVariables = cacheVariables;
  # Agents run under the T3 user service, outside login shells.
  systemd.user.sessionVariables = cacheVariables;
  services.t3-remote-control.enable = true;
  home.stateVersion = "26.05";
}
