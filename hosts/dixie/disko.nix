# Only the system disk is formatted at install time. The data pools are created
# once with `zpool-create` (see storage.nix), so reinstalling never touches them.
{ config, ... }:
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
    device = "/dev/disk/by-id/REPLACE-WITH-SYSTEM-SSD";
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
            passwordFile = "/tmp/dixie-disk-password";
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
}
