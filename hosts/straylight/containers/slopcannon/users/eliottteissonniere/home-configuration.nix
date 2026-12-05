{ config, inputs, ... }:
{
  imports = [ inputs.self.homeModules.profiles.coding ];
  home.persistence = {
    enable = true;
    # On disk, never backed up, and cleared on every container restart.
    cacheDirectory = "/var/tmp/${config.home.username}";
    directories = [ ".config" ];
  };
  services.t3-remote-control.enable = true;
  home.stateVersion = "26.05";
}
