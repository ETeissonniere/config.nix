{ config, ... }:
let
  passwordFile = "/tmp/straylight-disk-password";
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
          content = import ../../lib/luks.nix {
            name = "cryptroot";
            inherit passwordFile;
            content = {
              type = "filesystem";
              format = "ext4";
              mountpoint = "/persist";
            };
          };
        };
      };
    };
  };
  # Holds the `data` ZFS pool, which storage.nix declares and `zpool-create data` creates.
  disko.devices.disk.data = {
    type = "disk";
    device = "/dev/disk/by-path/pci-0000:02:00.0-nvme-1";
    content = {
      type = "gpt";
      partitions.data = {
        size = "100%";
        content = import ../../lib/luks.nix {
          name = "cryptdata";
          inherit passwordFile;
          content = null;
        };
      };
    };
  };
}
