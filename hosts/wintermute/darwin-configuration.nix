{ inputs, ... }:
{
  imports = [
    inputs.self.darwinModules.profiles.workstation
  ];

  services.nas.enable = true;
  services.time-machine.enable = true;
  nix.linux-builder.enable = true;
  nix.remoteBuilders.enable = true;

  # Compatibility baseline for this installation; do not bump during updates.
  system.stateVersion = 6;
}
