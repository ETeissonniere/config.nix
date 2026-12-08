{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.storage;
  zfs = config.boot.zfs.package;
  poolOf = dataset: lib.head (lib.splitString "/" dataset);
  keyFile = pool: "${cfg.keyDirectory}/${pool}.key";
  properties =
    flag: lib.mapAttrsToList (name: value: "${flag} ${lib.escapeShellArg "${name}=${value}"}");
  fixedPools = lib.filterAttrs (_: pool: !pool.removable) cfg.pools;
  spunDown = lib.filterAttrs (_: pool: pool.spinDownAfterMinutes != null) cfg.pools;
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
    # Snapshots another host sent, along with those of the datasets it created underneath.
    received = {
      hourly = 24;
      daily = 14;
      weekly = 8;
      monthly = 12;
    };
  };

  createPool = name: pool: ''
    ${name})
      ${lib.optionalString pool.encrypted ''
        if [ ! -e ${keyFile name} ]; then
          install -d -m 0700 ${cfg.keyDirectory}
          (umask 077; head -c 32 /dev/urandom > ${keyFile name})
          echo "Created ${keyFile name}. Keep a copy off this machine: the pool is unreadable without it."
        fi
      ''}
      zpool create -o ashift=12 -o autotrim=on \
        ${
          lib.concatStringsSep " " (
            properties "-O" (
              {
                mountpoint = "none";
                compression = "zstd";
                atime = "off";
                xattr = "sa";
                acltype = "posixacl";
                dnodesize = "auto";
              }
              // lib.optionalAttrs pool.encrypted {
                encryption = "aes-256-gcm";
                keyformat = "raw";
                keylocation = "file://${keyFile name}";
              }
            )
          )
        } \
        ${name} ${pool.layout} ${lib.escapeShellArgs pool.disks}
      ;;
  '';
in
{
  imports = [
    ../persistence
    ./replication.nix
  ];

  options.storage = {
    keyDirectory = lib.mkOption {
      type = lib.types.path;
      default = "/persist/zfs";
      description = "Where each encrypted pool's raw key lives, on a disk that is itself encrypted.";
    };
    pools = lib.mkOption {
      default = { };
      description = ''
        ZFS pools. Nothing creates them automatically: run `zpool-create <name>` once,
        which refuses disks that already hold data.
      '';
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            layout = lib.mkOption {
              type = lib.types.enum [
                ""
                "mirror"
                "raidz1"
                "raidz2"
              ];
              default = "";
              description = "How the disks are combined; empty for a single disk.";
            };
            disks = lib.mkOption {
              type = lib.types.listOf lib.types.path;
              description = "Stable device paths, such as /dev/disk/by-id entries.";
            };
            encrypted = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "Native encryption for every dataset, with the key in `storage.keyDirectory`.";
            };
            removable = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "Imported only by the job that uses it, never at boot.";
            };
            spinDownAfterMinutes = lib.mkOption {
              type = lib.types.nullOr lib.types.ints.positive;
              default = null;
              description = "Idle time before the pool's disks are spun down; null leaves them spinning.";
            };
          };
        }
      );
    };
    datasets = lib.mkOption {
      default = { };
      description = "Datasets, by `pool/path`. A missing one is created at boot; none is ever destroyed.";
      type = lib.types.attrsOf (
        lib.types.submodule (
          { name, ... }:
          {
            options = {
              mountpoint = lib.mkOption {
                type = lib.types.path;
                default = "/${name}";
              };
              properties = lib.mkOption {
                type = lib.types.attrsOf lib.types.str;
                default = { };
                description = "ZFS properties set when the dataset is created; later changes are not applied.";
              };
              snapshots = lib.mkOption {
                type = lib.types.nullOr (lib.types.enum (lib.attrNames retention));
                default = null;
                description = "How often to snapshot the dataset, or `received` to only prune what another host sends; null does neither.";
              };
            };
          }
        )
      );
    };
  };

  config = lib.mkIf (cfg.pools != { }) {
    assertions = lib.mapAttrsToList (name: _: {
      assertion = fixedPools ? ${poolOf name};
      message = "storage.datasets.\"${name}\" needs a non-removable pool declared in storage.pools.";
    }) cfg.datasets;

    boot.supportedFilesystems.zfs = true;
    boot.zfs.forceImportRoot = false;
    services.zfs.autoScrub = {
      enable = true;
      pools = lib.attrNames fixedPools;
    };

    environment.systemPackages = [
      (pkgs.writeShellApplication {
        name = "zpool-create";
        runtimeInputs = [
          zfs
          pkgs.coreutils
        ];
        text = ''
          case "''${1:-}" in
          ${lib.concatStrings (lib.mapAttrsToList createPool cfg.pools)}
          *)
            echo "usage: zpool-create <${lib.concatStringsSep "|" (lib.attrNames cfg.pools)}>" >&2
            exit 1
            ;;
          esac
        '';
      })
    ];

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
        lib.mapAttrsToList (name: dataset: ''
          if zpool list -H ${poolOf name} > /dev/null 2>&1 && ! zfs list -H ${name} > /dev/null 2>&1; then
            zfs create -p -o mountpoint=legacy ${lib.concatStringsSep " " (properties "-o" dataset.properties)} ${name}
          fi
        '') cfg.datasets
      );
    };

    fileSystems = lib.mapAttrs' (
      name: dataset:
      lib.nameValuePair dataset.mountpoint {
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

    services.sanoid = lib.mkIf (snapshotted != { }) {
      enable = true;
      templates = lib.mapAttrs (
        name: keep:
        keep
        // {
          autosnap = name != "received";
          autoprune = true;
        }
      ) retention;
      datasets = lib.mapAttrs (_: dataset: {
        useTemplate = [ dataset.snapshots ];
        recursive = dataset.snapshots == "received";
      }) snapshotted;
    };

    systemd.services.hd-idle = lib.mkIf (spunDown != { }) {
      description = "Spin down idle pool disks";
      wantedBy = [ "multi-user.target" ];
      serviceConfig.ExecStart = "${lib.getExe pkgs.hd-idle} -i 0 ${
        lib.concatStringsSep " " (
          lib.concatLists (
            lib.mapAttrsToList (
              _: pool: map (disk: "-a ${disk} -i ${toString (pool.spinDownAfterMinutes * 60)}") pool.disks
            ) spunDown
          )
        )
      }";
    };
  };
}
