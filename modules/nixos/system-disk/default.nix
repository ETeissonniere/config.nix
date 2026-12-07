# A tmpfs root with /nix and /persist on one TPM-unlocked LUKS disk, for disko.
{
  config,
  inputs,
  lib,
  ...
}:
{
  imports = [ inputs.disko.nixosModules.disko ];

  options.systemDisk.device = lib.mkOption {
    type = lib.types.path;
    description = "The disk the system is installed on; it is erased at install time.";
  };

  config.disko.devices = {
    nodev = {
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
    disk.system = {
      type = "disk";
      inherit (config.systemDisk) device;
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
            content = import ../../../lib/luks.nix {
              inherit (config.networking) hostName;
              name = "cryptroot";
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
  };
}
