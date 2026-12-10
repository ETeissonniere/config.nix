{
  config,
  inputs,
  lib,
  ...
}:
{
  storage.datasets = {
    "tank/backups" = { };
    "tank/backups/straylight" = { };
  };
  services.sanoid.datasets."tank/backups/straylight" = {
    autosnap = false;
    autoprune = true;
    recursive = true;
    hourly = 24;
    daily = 14;
    weekly = 8;
    monthly = 12;
  };

  users.groups.replication = { };
  users.users.replication = {
    isSystemUser = true;
    group = "replication";
    useDefaultShell = true;
    openssh.authorizedKeys.keys = map (key: "restrict ${key}") (
      lib.attrValues inputs.self.lib.keys.replication
    );
  };
  systemd.services.replication-permissions = {
    description = "Let sending hosts add datasets and snapshots, but not delete them";
    wantedBy = [ "multi-user.target" ];
    unitConfig.RequiresMountsFor = [ "/tank/backups" ];
    serviceConfig.Type = "oneshot";
    path = [ config.boot.zfs.package ];
    script = "zfs allow -u replication create,mount,receive tank/backups";
  };
}
