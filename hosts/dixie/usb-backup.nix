# Copies every dataset marked `backup` to the external SSD in the `vault` pool.
{
  config,
  lib,
  pkgs,
  utils,
  ...
}:
let
  pool = "vault";
  disk = lib.head config.storage.pools.${pool}.disks;
  device = "${utils.escapeSystemdPath disk}.device";
  datasets = lib.attrNames (lib.filterAttrs (_: dataset: dataset.backup) config.storage.datasets);
in
{
  # Runs when the SSD is plugged in, and nightly while it stays connected.
  systemd.services.usb-backup = {
    description = "Copy selected datasets to the external SSD";
    wantedBy = [ device ];
    after = [ device ];
    startAt = "*-*-* 04:30:00";
    unitConfig.ConditionPathExists = disk;
    serviceConfig.Type = "oneshot";
    path = [
      config.boot.zfs.package
      pkgs.sanoid
    ];
    # Raw sends keep the copies encrypted with the source pool's key.
    # The pool is exported afterward, so the SSD can be unplugged at any other time.
    script = ''
      zpool import -N ${pool}
      trap 'zpool export ${pool}' EXIT
      failed=0
      for dataset in ${lib.escapeShellArgs datasets}; do
        syncoid --no-sync-snap --sendoptions=w --delete-target-snapshots \
          "$dataset" "${pool}/''${dataset//\//-}" || failed=1
      done
      exit "$failed"
    '';
  };
}
