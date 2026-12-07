{
  config,
  lib,
  pkgs,
  utils,
  ...
}:
let
  cfg = config.services.usb-backup;
  pool = "vault";
  device = "${utils.escapeSystemdPath cfg.disk}.device";
in
{
  options.services.usb-backup = {
    disk = lib.mkOption {
      type = lib.types.path;
      default = "/dev/disk/by-id/REPLACE-WITH-USB-SSD";
      description = "The external SSD, as a /dev/disk/by-id path.";
    };
    datasets = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Snapshotted datasets copied to the external SSD, with their snapshot history.";
    };
  };

  config = {
    assertions = map (dataset: {
      assertion = (config.storage.datasets.${dataset}.snapshots or null) != null;
      message = "services.usb-backup.datasets: ${dataset} must be a declared dataset with snapshots.";
    }) cfg.datasets;

    # Runs when the SSD is plugged in, and nightly while it stays connected.
    systemd.services.usb-backup = {
      description = "Copy selected datasets to the external SSD";
      wantedBy = [ device ];
      after = [ device ];
      startAt = "*-*-* 04:30:00";
      unitConfig.ConditionPathExists = cfg.disk;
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
        for dataset in ${lib.escapeShellArgs cfg.datasets}; do
          syncoid --no-sync-snap --sendoptions=w --delete-target-snapshots \
            "$dataset" "${pool}/''${dataset//\//-}" || failed=1
        done
        exit "$failed"
      '';
    };
  };
}
