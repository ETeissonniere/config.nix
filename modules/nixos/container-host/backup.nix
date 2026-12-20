{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  backedUpContainers = lib.filterAttrs (
    _: container: container.backup.paths != [ ]
  ) config.containers;
  backedUpServices = map (name: "restic-backups-${name}.service") (lib.attrNames backedUpContainers);
  nasShare = config.services.nas-backups.nasShare;
  mountPoint = "/mnt/nas-backups";
in
{
  options.services.nas-backups.nasShare = lib.mkOption {
    type = lib.types.nonEmptyStr;
    default = "//nas.teiss.org/personal_folder";
    description = "SMB share where the host's restic repository is stored.";
  };

  options.containers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options.backup = {
          paths = lib.mkOption {
            type = lib.types.listOf lib.types.nonEmptyStr;
            default = [ ];
            description = "Host paths, inside the container's volumes, to back up to the NAS.";
          };
          exclude = lib.mkOption {
            type = lib.types.listOf lib.types.nonEmptyStr;
            default = [ ];
            description = "Host paths or restic exclude patterns to omit from backups.";
          };
          sqlite = lib.mkOption {
            type = lib.types.listOf lib.types.nonEmptyStr;
            default = [ ];
            description = "Host paths of SQLite databases (with optional * wildcards) to snapshot online.";
          };
        };
      }
    );
  };

  config = lib.mkIf (config.boot.enableContainers && backedUpContainers != { }) {
    age.secrets = {
      nas-backup-creds.rekeyFile = inputs.self.lib.secrets.shared.nas-backup-creds;
      restic-password.rekeyFile = inputs.self.lib.secrets.shared.restic-password;
    };
    # mount.cifs resolves .local names through libc, which needs the Avahi NSS plugin.
    services.avahi = lib.mkIf (builtins.match "//[^/]+\\.local/.*" nasShare != null) {
      enable = true;
      nssmdns4 = true;
    };
    fileSystems.${mountPoint} = {
      device = nasShare;
      fsType = "cifs";
      options = [
        "credentials=${config.age.secrets.nas-backup-creds.path}"
        "vers=3.1.1"
        "seal"
        "uid=0"
        "gid=0"
        "file_mode=0600"
        "dir_mode=0700"
        "nosuid"
        "nodev"
        "noexec"
        "_netdev"
        "nofail"
        "x-systemd.automount"
        "x-systemd.idle-timeout=5min"
        "x-systemd.mount-timeout=30s"
      ];
    };
    systemd.timers.container-backups = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = "*-*-* 03:00:00";
        RandomizedDelaySec = "15min";
        Persistent = true;
      };
    };

    systemd.services = {
      container-backups = {
        wants = backedUpServices;
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${pkgs.coreutils}/bin/true";
        };
      };
    }
    // lib.mapAttrs' (
      name: _:
      lib.nameValuePair "restic-backups-${name}" {
        after = map (n: "restic-backups-${n}.service") (
          lib.filter (n: n < name) (lib.attrNames backedUpContainers)
        );
        unitConfig.RequiresMountsFor = [ mountPoint ];
        serviceConfig = {
          UMask = "0077";
          ExecStartPre = lib.mkBefore [
            "${pkgs.util-linux}/bin/findmnt --mountpoint ${mountPoint} --types cifs --output TARGET"
          ];
        };
      }
    ) backedUpContainers;

    services.restic.backups = lib.mapAttrs (
      name: container:
      let
        inherit (container.backup) exclude;
        stage = "/run/restic-backups-${name}/sqlite";
        databases = container.backup.sqlite;
        shellGlob =
          pattern: lib.concatStringsSep "*" (map lib.escapeShellArg (lib.splitString "*" pattern));
      in
      {
        repository = "${mountPoint}/${config.networking.hostName}/restic";
        passwordFile = config.age.secrets.restic-password.path;
        initialize = true;
        timerConfig = null;
        extraBackupArgs = [
          "--retry-lock 30m"
          "--tag ${name}"
        ];
        pruneOpts = [
          "--retry-lock 30m"
          "--group-by host,tags"
          "--tag ${name}"
          "--keep-daily 14"
          "--keep-weekly 8"
          "--keep-monthly 12"
        ];
        checkOpts = [
          "--retry-lock 30m"
          "--read-data-subset=5%"
        ];
        paths = container.backup.paths ++ lib.optional (databases != [ ]) stage;
        exclude =
          exclude
          ++ lib.concatMap (
            db:
            map (suffix: "${db}${suffix}") [
              ""
              "-wal"
              "-shm"
              "-journal"
            ]
          ) databases;
        backupPrepareCommand = lib.mkIf (databases != [ ]) ''
          set -e
          mkdir -p -- ${lib.escapeShellArg stage}
          for db in ${lib.concatMapStringsSep " " shellGlob databases}; do
            [ -f "$db" ] && [ ! -L "$db" ] || continue
            for pattern in ${lib.escapeShellArgs exclude}; do
              case "$db/" in $pattern/*) continue 2 ;; esac
            done
            dst=${lib.escapeShellArg stage}"$db"
            mkdir -p -- "$(dirname -- "$dst")"
            (
              cd -- "$(dirname -- "$dst")"
              ${lib.getExe pkgs.sqlite} -bail -readonly "$db" ".timeout 30000" ".backup .snapshot"
              mv -- .snapshot "$dst"
            )
          done
        '';
      }
    ) backedUpContainers;
  };
}
