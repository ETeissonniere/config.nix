{ inputs, ... }:
{
  imports = [ inputs.self.homeModules.profiles.coding ];
  services.t3-remote-control.enable = true;
  home.stateVersion = "26.05";
}
