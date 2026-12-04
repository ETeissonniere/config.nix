{ config, inputs, ... }:
{
  imports = [
    inputs.self.nixosModules.profiles.server

    inputs.self.nixosModules.container-host
    inputs.self.nixosModules.ephemeral-root
    inputs.self.nixosModules.lan-time
    inputs.self.nixosModules.nix-builder
    inputs.self.nixosModules.nvidia
    inputs.self.nixosModules.profiles.reverse-proxy
    inputs.self.nixosModules.secure-boot
    inputs.self.nixosModules.wake-on-lan

    inputs.disko.nixosModules.disko

    ./backup.nix
    ./containers
    ./disko.nix
    ./persistence.nix
    ./secrets.nix
  ];

  containerHost.network.mainNetworkInterface = "enp12s0";
  services.caddy.environmentFile = config.age.secrets.slopkiddy-caddy-environment.path;

  hardware.cpu.amd.updateMicrocode = true;
  boot.initrd.availableKernelModules = [
    "ahci"
    "nvme"
    "xhci_pci"
    "usbhid"
    "usb_storage"
    "sd_mod"
  ];

  # Compatibility baseline for this installation; do not bump during updates.
  system.stateVersion = "26.05";
}
