{
  config,
  lib,
  options,
  pkgs,
  ...
}:
let
  cfg = config.services.nas-backups;
  mountPoint = "/mnt/nas-backups";
  backupRoot = "/persist/backup-staging";
  resticJobs = options.services.restic.backups.type;
  jobModules = [
    (
      { name, ... }:
      {
        options.stopService = lib.mkOption {
          type = lib.types.nullOr lib.types.nonEmptyStr;
          default = null;
          description = "Service to stop while copying the job's paths, then restart before uploading.";
        };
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
  # Local repositories need no CIFS mount or mount verification.
  jobUsesNas =
    job:
    job.repository != null
    && (job.repository == mountPoint || lib.hasPrefix "${mountPoint}/" job.repository);
  nasJobs = lib.filterAttrs (_: jobUsesNas) cfg.jobs;
  stagedJobs = lib.filterAttrs (_: job: job.stopService != null) cfg.jobs;
  validSource =
    path:
    let
      source = /. + path;
      staging = /. + backupRoot;
    in
    lib.hasPrefix "/" path
    && lib.path.subpath.isValid (lib.removePrefix "/" path)
    && !(lib.path.hasPrefix source staging || lib.path.hasPrefix staging source);
in
{
  options.services.nas-backups = {
    nasShare = lib.mkOption {
      type = lib.types.nonEmptyStr;
      description = "SMB share where the host's restic repository is stored.";
      example = "//nas.local/backups";
    };
    nasCredentials = lib.mkOption {
      type = lib.types.externalPath;
      description = "Runtime path to a mount.cifs credentials file.";
    };
    encryptionKeyFile = lib.mkOption {
      type = lib.types.externalPath;
      description = "Runtime path to the restic repository encryption key file.";
    };
    jobs = lib.mkOption {
      type = resticJobs.substSubModules (resticJobs.getSubModules ++ jobModules);
      default = { };
      description = "NAS backup jobs, each configured with services.restic.backups options.";
    };
  };

  config = lib.mkIf (cfg.jobs != { }) {
    # mount.cifs resolves .local names through libc, which needs the Avahi NSS plugin.
    services.avahi =
      lib.mkIf (nasJobs != { } && builtins.match "//[^/]+\\.local/.*" cfg.nasShare != null)
        {
          enable = true;
          nssmdns4 = true;
        };
    fileSystems.${mountPoint} = lib.mkIf (nasJobs != { }) {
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
      (lib.mapAttrs (name: job: _: {
        imports = jobModules;
        # Restic sees the stable copy, while the host declares the actual source paths.
        options = lib.optionalAttrs (job.stopService != null) {
          paths = lib.mkOption {
            apply = paths: if paths == null then null else map (p: "${backupRoot}/${name}${p}") paths;
          };
          exclude = lib.mkOption {
            apply = map (p: if lib.hasPrefix "/" p then "${backupRoot}/${name}${p}" else p);
          };
        };
      }) cfg.jobs)
    ];
    systemd.tmpfiles.rules = lib.optional (stagedJobs != { }) "d ${backupRoot} 0700 root root -";
    assertions = lib.mapAttrsToList (name: job: {
      assertion =
        lib.path.subpath.isValid name
        && name != "."
        && !(lib.hasInfix "/" name)
        && job.paths != null
        && job.paths != [ ]
        && lib.all validSource job.paths;
      message = "NAS backup ${name} with stopService needs a plain job name and absolute source paths without traversal or overlap with ${backupRoot}.";
    }) stagedJobs;
    systemd.services = lib.mapAttrs' (
      name: job:
      let
        usesNas = jobUsesNas job;
        stage = lib.escapeShellArg "${backupRoot}/${name}";
        marker = ''"$RUNTIME_DIRECTORY/restart-service"'';
        systemctl = "${pkgs.systemd}/bin/systemctl";
        service = lib.escapeShellArg job.stopService;
        restart = ''
          ${systemctl} start -- ${service} && rm -- ${marker}
        '';
      in
      lib.nameValuePair "restic-backups-${name}" (_: {
        # Hold the lock from staging and initialization through pruning and checks.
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
          unitConfig.RequiresMountsFor = lib.mkIf usesNas [ mountPoint ];
          serviceConfig = {
            UMask = "0077";
            ExecStartPre = lib.mkIf usesNas (
              lib.mkBefore [
                "${pkgs.util-linux}/bin/findmnt --mountpoint ${mountPoint} --types cifs --output TARGET"
              ]
            );
          };
          preStart = lib.mkIf (job.stopService != null) (
            lib.mkBefore ''
              (
                ${systemctl} is-active --quiet -- ${service}
                rm -rf -- ${stage}
                mkdir -m 0700 -- ${stage}
                touch -- ${marker}
                resume() { ${restart} }
                trap 'resume || exit 1' EXIT
                ${systemctl} stop -- ${service}
                ${lib.getExe pkgs.rsync} -aHAXR --numeric-ids \
                  ${lib.escapeShellArgs (map (pattern: "--exclude=${pattern}") job.exclude)} \
                  -- ${lib.escapeShellArgs job.paths} ${stage}/
              )
            ''
          );
          # ExecStopPost also runs if stopping the service or copying its files failed.
          postStop = lib.mkIf (job.stopService != null) (
            lib.mkBefore ''
              if [ -e ${marker} ]; then
                ${restart}
              fi
              rm -rf -- ${stage}
            ''
          );
        };
      })
    ) cfg.jobs;
  };
}
