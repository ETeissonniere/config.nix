{
  config,
  inputs,
  lib,
  options,
  pkgs,
  ...
}:
let
  cfg = config.services.nas-backups;
  mountPoint = "/mnt/nas-backups";
  resticJobs = options.services.restic.backups.type;
  jobModules = [
    (
      { name, ... }:
      {
        config = {
          repository = lib.mkDefault "${mountPoint}/${config.networking.hostName}/restic";
          passwordFile = lib.mkDefault cfg.encryptionKeyFile;
          initialize = lib.mkDefault true;
          timerConfig = lib.mkDefault {
            OnCalendar = "*-*-* 03:00:00";
            RandomizedDelaySec = "15min";
            Persistent = true;
          };
          extraBackupArgs = [
            "--retry-lock 30m"
            "--tag ${name}"
          ];
          pruneOpts = lib.mkDefault [
            "--retry-lock 30m"
            "--group-by host,tags"
            "--tag ${name}"
            "--keep-daily 14"
            "--keep-weekly 8"
            "--keep-monthly 12"
          ];
          checkOpts = lib.mkDefault [
            "--retry-lock 30m"
            "--read-data-subset=5%"
          ];
        };
      }
    )
  ];
in
{
  options.services.nas-backups = {
    nasShare = lib.mkOption {
      type = lib.types.nonEmptyStr;
      default = "//nas.teiss.org/personal_folder";
      description = "SMB share where the host's restic repository is stored.";
      example = "//nas.local/backups";
    };
    nasCredentials = lib.mkOption {
      type = lib.types.externalPath;
      default = config.age.secrets.nas-backup-creds.path;
      defaultText = lib.literalExpression "config.age.secrets.nas-backup-creds.path";
      description = "Runtime path to a mount.cifs credentials file.";
    };
    encryptionKeyFile = lib.mkOption {
      type = lib.types.externalPath;
      default = config.age.secrets.restic-password.path;
      defaultText = lib.literalExpression "config.age.secrets.restic-password.path";
      description = "Runtime path to the restic repository encryption key file.";
    };
    jobs = lib.mkOption {
      type = resticJobs.substSubModules (resticJobs.getSubModules ++ jobModules);
      default = { };
      description = "NAS backup jobs, each configured with services.restic.backups options.";
    };
  };

  config = lib.mkIf (cfg.jobs != { }) {
    age.secrets = {
      nas-backup-creds.rekeyFile = inputs.self.lib.secrets.shared.nas-backup-creds;
      restic-password.rekeyFile = inputs.self.lib.secrets.shared.restic-password;
    };
    # mount.cifs resolves .local names through libc, which needs the Avahi NSS plugin.
    services.avahi = lib.mkIf (builtins.match "//[^/]+\\.local/.*" cfg.nasShare != null) {
      enable = true;
      nssmdns4 = true;
    };
    fileSystems.${mountPoint} = {
      device = cfg.nasShare;
      fsType = "cifs";
      options = [
        "credentials=${cfg.nasCredentials}"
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

    services.restic.backups = lib.mkMerge [
      (lib.mkAliasDefinitions options.services.nas-backups.jobs)
      (lib.mapAttrs (_: _: { ... }: { imports = jobModules; }) cfg.jobs)
    ];
    systemd.services = lib.mapAttrs' (
      name: job:
      lib.nameValuePair "restic-backups-${name}" (_: {
        # Hold the lock from initialization through pruning and checks.
        options.serviceConfig = lib.mkOption {
          apply =
            settings:
            settings
            // {
              ExecStartPre = [ ];
              ExecStart = [
                "${pkgs.util-linux}/bin/flock /run/nas-backups.lock ${pkgs.writeShellScript "run-backup-${name}" ''
                  set -e
                  ${lib.concatLines ((settings.ExecStartPre or [ ]) ++ settings.ExecStart)}
                ''}"
              ];
            };
        };
        config = {
          unitConfig.RequiresMountsFor = [ mountPoint ];
          serviceConfig = {
            UMask = "0077";
            ExecStartPre = lib.mkBefore [
              "${pkgs.util-linux}/bin/findmnt --mountpoint ${mountPoint} --types cifs --output TARGET"
            ];
          };
        };
      })
    ) cfg.jobs;
  };
}
