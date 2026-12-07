{ inputs, ... }:
{
  imports = [
    inputs.self.homeModules.profiles.coding
    inputs.rex.homeModules.default
  ];
  services.t3-remote-control.enable = true;
  services.rex.enable = true;
  home.stateVersion = "26.05";
}
