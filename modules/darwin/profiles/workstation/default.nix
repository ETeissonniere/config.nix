{ inputs, lib, ... }:
{
  imports = [
    ./apps.nix
    ./dock.nix
    ./hermes.nix
    ./system-defaults.nix
    inputs.self.darwinModules.nas
    inputs.self.darwinModules.time-machine
    inputs.self.darwinModules.linux-builder
    inputs.self.darwinModules.nix-remote-builders
  ];

  nix.linux-builder.config.virtualisation = {
    cores = 6;
    memorySize = lib.mkForce (6 * 1024);
    darwin-builder.diskSize = 64 * 1024;
    fileSystems."/".autoResize = true;
  };
}
