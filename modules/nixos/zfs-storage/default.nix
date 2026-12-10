{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.storage;
  zfs = config.boot.zfs.package;
  poolOf = dataset: lib.head (lib.splitString "/" dataset);
  snapshotted = lib.filterAttrs (_: dataset: dataset.snapshots != null) cfg.datasets;
  retention = {
    hourly = {
      hourly = 24;
      daily = 14;
      weekly = 8;
      monthly = 6;
    };
    # One write a day, so spun-down disks are not woken every hour.
    daily = {
      hourly = 0;
      daily = 14;
      weekly = 8;
      monthly = 12;
    };
  };

  mounts = lib.mapAttrs' (
    name: _:
    lib.nameValuePair "/${name}" {
      device = name;
      fsType = "zfs";
      options = [
        # A pool that is absent or not created yet must not stop the boot.
        "nofail"
        # nofail drops this ordering, and tmpfiles would then create directories under the mountpoint.
        "x-systemd.before=local-fs.target"
        "x-systemd.requires=zfs-datasets.service"
      ];
    }
  ) cfg.datasets;
in
{
  options.storage.datasets = lib.mkOption {
    default = { };
    description = ''
      Datasets, by `pool/path`, mounted at the same path. A missing one is created
      at boot once its pool exists; none is ever destroyed. Pools are created by hand.
    '';
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          snapshots = lib.mkOption {
            type = lib.types.nullOr (lib.types.enum (lib.attrNames retention));
            default = null;
            description = "How often to snapshot the dataset; null takes none.";
          };
          backup = lib.mkEnableOption "copying the dataset and its snapshot history off this host";
        };
      }
    );
  };

  config = lib.mkIf (cfg.datasets != { }) (
    {
      assertions = lib.mapAttrsToList (name: dataset: {
        assertion = dataset.backup -> dataset.snapshots != null;
        message = "storage.datasets.\"${name}\".backup needs snapshots.";
      }) cfg.datasets;

      boot.supportedFilesystems.zfs = true;
      boot.zfs.forceImportRoot = false;
      services.zfs.autoScrub.enable = true;

      systemd.services.zfs-datasets = {
        description = "Create declared ZFS datasets that do not exist yet";
        after = [ "zfs-import.target" ];
        before = [ "local-fs.target" ];
        wantedBy = [ "local-fs.target" ];
        unitConfig.DefaultDependencies = false;
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        path = [ zfs ];
        script = lib.concatStrings (
          lib.mapAttrsToList (name: _: ''
            if zpool list -H ${poolOf name} > /dev/null 2>&1 && ! zfs list -H ${name} > /dev/null 2>&1; then
              zfs create -p -o mountpoint=legacy ${name}
            fi
          '') cfg.datasets
        );
      };

      fileSystems = mounts;

      services.sanoid = lib.mkIf (snapshotted != { }) {
        enable = true;
        templates = lib.mapAttrs (
          _: keep:
          keep
          // {
            autosnap = true;
            autoprune = true;
          }
        ) retention;
        datasets = lib.mapAttrs (_: dataset: { useTemplate = [ dataset.snapshots ]; }) snapshotted;
      };

      systemd.services.zpool-health = {
        description = "Check that every imported pool is healthy";
        startAt = "hourly";
        path = [ zfs ];
        script = ''
          status=$(zpool status -x)
          echo "$status"
          [ "$status" = "all pools are healthy" ] || [ "$status" = "no pools available" ]
        '';
        serviceConfig.Type = "oneshot";
      };
    }
    # The test VM takes its mounts from here instead of `fileSystems`.
    // lib.optionalAttrs (options.virtualisation ? fileSystems) {
      virtualisation.fileSystems = mounts;
    }
  );
}
