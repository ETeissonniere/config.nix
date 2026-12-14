{ inputs, ... }:
{
  imports = [
    inputs.self.darwinModules.profiles.workstation
    inputs.self.darwinModules.profiles.desktop
  ];

  services.nas.enable = true;
  services.time-machine.enable = true;
  services.linux-builder.enable = true;
  nix.remoteBuilders.enable = true;

  # Compatibility baseline for this installation; do not bump during updates.
  system.stateVersion = 6;
}
