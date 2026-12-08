{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
{
  # ZFS refuses to import a pool last used by a host with another ID.
  networking.hostId = "64697869";

  storage.pools = {
    # App state lives here so the hard drives can stay spun down.
    fast.disks = [ "/dev/disk/by-id/REPLACE-WITH-INTERNAL-SSD" ];
    tank = {
      layout = "raidz1";
      disks = [
        "/dev/disk/by-id/REPLACE-WITH-HDD-1"
        "/dev/disk/by-id/REPLACE-WITH-HDD-2"
        "/dev/disk/by-id/REPLACE-WITH-HDD-3"
        "/dev/disk/by-id/REPLACE-WITH-HDD-4"
      ];
    };
    # Holds raw copies of encrypted datasets, so it needs no encryption of its own.
    vault = {
      disks = [ "/dev/disk/by-id/REPLACE-WITH-USB-SSD" ];
      encrypted = false;
    };
  };

  storage.received = {
    dataset = "tank/backups";
    from = inputs.self.lib.keys.replication;
  };

  services.smartd = {
    enable = true;
    # Health, attributes and error logs; a short self-test nightly and a long one monthly.
    # Disks in standby are skipped rather than woken.
    defaults.monitored = "-a -o on -S on -n standby,q -s (S/../.././03|L/../01/./04) -W 4,45,55";
  };

  systemd.services.hd-idle = {
    description = "Spin down the hard drives after 20 idle minutes";
    wantedBy = [ "multi-user.target" ];
    serviceConfig.ExecStart = "${lib.getExe pkgs.hd-idle} -i 0 ${
      lib.concatMapStringsSep " " (disk: "-a ${disk} -i 1200") config.storage.pools.tank.disks
    }";
  };
}
