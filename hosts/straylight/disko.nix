{ config, ... }:
let
  inherit (import ../../lib/crypto.nix) disk;
  encryptedFilesystem = name: mountpoint: {
    type = "luks";
    inherit name;
    # Supplied only at install time; delete afterward. Never put it in the Nix store.
    passwordFile = "/tmp/straylight-disk-password";
    extraFormatArgs = disk.luksFormatArgs;
    settings = {
      crypttabExtraOpts = [ "tpm2-device=auto" ];
      # Allow fstrim to do its job.
      allowDiscards = true;
    };
    content = {
      type = "filesystem";
      format = "ext4";
      inherit mountpoint;
    };
  };
in
{
  disko.devices.nodev = {
    "/" = {
      fsType = "tmpfs";
      device = "none";
      # The ephemeral-root profile supplies the running system's tmpfs options.
      mountOptions = [ "defaults" ];
    };
    "/nix" = {
      fsType = "none";
      device = "/persist/nix";
      mountOptions = [ "bind" ];
      # Disko mounts /persist first because it contains this bind's source.
      preMountHook = "mkdir -p ${config.disko.rootMountPoint}/persist/nix";
    };
  };

  disko.devices.disk.system = {
    type = "disk";
    device = "/dev/disk/by-path/pci-0000:10:00.0-nvme-1";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        root = {
          size = "100%";
          content = encryptedFilesystem "cryptroot" "/persist";
        };
      };
    };
  };
  disko.devices.disk.data = {
    type = "disk";
    device = "/dev/disk/by-path/pci-0000:02:00.0-nvme-1";
    content = {
      type = "gpt";
      partitions.data = {
        size = "100%";
        content = encryptedFilesystem "cryptdata" "/data";
      };
    };
  };
}
