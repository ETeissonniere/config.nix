{ config, inputs, ... }:
{
  imports = [
    inputs.self.nixosModules.profiles.server

    inputs.self.nixosModules.container-host
    inputs.self.nixosModules.ephemeral-root
    inputs.self.nixosModules.lan-time
    inputs.self.nixosModules.secure-boot
    inputs.self.nixosModules.system-disk
    inputs.self.nixosModules.zfs-storage

    ./health.nix
    ./leds.nix
    ./received-backups.nix
    ./redirects.nix
    ./shares.nix
    ./sso.nix
    ./storage.nix
    ./usb-backup.nix
  ];

  systemDisk.device = "/dev/disk/by-id/REPLACE-WITH-SYSTEM-SSD";
  containerHost.network.mainNetworkInterface = "REPLACE-NIC";
  services.caddy.environmentFile = "${config.age.secretsDir}/caddy-environment";

  hardware.cpu.intel.updateMicrocode = true;
  hardware.graphics.enable = true;
  # Guests run in their own user namespace, where the host's render group does not exist.
  services.udev.extraRules = ''
    SUBSYSTEM=="drm", KERNEL=="renderD*", MODE="0666"
  '';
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
