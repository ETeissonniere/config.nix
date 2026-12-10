{ config, ... }:
{
  systemDisk.device = "/dev/disk/by-path/pci-0000:10:00.0-nvme-1";

  # Holds the `data` ZFS pool, which storage.nix declares and `zpool-create data` creates.
  disko.devices.disk.data = {
    type = "disk";
    device = "/dev/disk/by-path/pci-0000:02:00.0-nvme-1";
    content = {
      type = "gpt";
      partitions.data = {
        size = "100%";
        content = import ../../lib/luks.nix {
          inherit (config.networking) hostName;
          name = "cryptdata";
          content = null;
        };
      };
    };
  };
}
