{ config, inputs, ... }:
{
  imports = [
    inputs.self.nixosModules.profiles.server

    inputs.self.nixosModules.container-host
    inputs.self.nixosModules.ephemeral-root
    inputs.self.nixosModules.lan-time
    inputs.self.nixosModules.secure-boot
    inputs.self.nixosModules.zfs-storage

    inputs.disko.nixosModules.disko

    ./builder.nix
    ./disko.nix
    ./monitoring.nix
    ./redirects.nix
    ./shares.nix
    ./sso.nix
    ./storage.nix
    ./usb-backup.nix
  ];

  containerHost.network.mainNetworkInterface = "REPLACE-NIC";
  services.caddy.environmentFile = "${config.age.secretsDir}/caddy-environment";

  hardware.cpu.intel.updateMicrocode = true;
  boot.initrd.availableKernelModules = [
    "ahci"
    "nvme"
    "xhci_pci"
    "usbhid"
    "usb_storage"
    "sd_mod"
  ];

  # Compatibility baseline for this installation; do not bump during updates.
  system.stateVersion = "27.05";
}
