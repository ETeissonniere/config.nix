{
  config,
  hostName,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.nas-backups;
  user = config.users.users.${config.system.primaryUser};
  asUser = "/bin/launchctl asuser ${toString user.uid} /usr/bin/sudo -H -u ${lib.escapeShellArg user.name}";
  smbArgs = lib.escapeShellArgs [
    "-s"
    cfg.smbServerHost
    "-a"
    cfg.smbAccount
    "-r"
    "smb "
  ];
  resticArgs =
    name:
    lib.escapeShellArgs [
      "-s"
      "nix-nas-backups-restic-${name}"
      "-a"
      hostName
    ];

  addKeychainPassword =
    {
      kind,
      args,
      agePasswordFile,
      allowApps,
    }:
    ''
      ${
        inputs.self.lib.darwin.decryptAgeSePassword {
          inherit pkgs user agePasswordFile;
          inherit (cfg) ageIdentityFile;
        }
      } |
        /usr/bin/expect -N -n ${../../darwin/nas-password-prompt.exp} \
          /usr/bin/security add-${kind}-password -U ${args} -T "" \
          ${lib.concatMapStringsSep " " (app: "-T ${lib.escapeShellArg app}") allowApps} -w
    '';

  installCredentials = pkgs.writeShellScript "nas-backups-install-credentials" ''
    set -euo pipefail
    export PATH=/usr/bin:/bin
    stateDir=${lib.escapeShellArg "${user.home}/Library/Application Support/nix-nas-backups"}
    if [ "$(cat "$stateDir/credential-revision" 2>/dev/null || true)" = "$0" ] &&
        /usr/bin/security find-internet-password ${smbArgs} >/dev/null 2>&1 ${
          lib.concatMapStrings (
            name: "&& /usr/bin/security find-generic-password ${resticArgs name} >/dev/null 2>&1 "
          ) (builtins.attrNames cfg.jobs)
        }; then
      exit 0
    fi
    ${addKeychainPassword {
      kind = "internet";
      args = smbArgs;
      agePasswordFile = cfg.ageSmbPasswordFile;
      allowApps = [
        "/sbin/mount_smbfs"
        "/System/Library/CoreServices/NetAuthAgent.app"
      ];
    }}
    ${lib.concatStringsSep "\n" (
      lib.mapAttrsToList (
        name: job:
        addKeychainPassword {
          kind = "generic";
          args = resticArgs name;
          agePasswordFile = job.encryptionKeyFile;
          allowApps = [ "/usr/bin/security" ];
        }
      ) cfg.jobs
    )}
    mkdir -p "$stateDir"
    printf '%s\n' "$0" > "$stateDir/credential-revision"
  '';

  mkJobScript =
    name: job:
    pkgs.writeShellScript "nas-backups-${name}" ''
      set -euo pipefail
      umask 0077
      export PATH=${lib.makeBinPath [ pkgs.restic ]}:/usr/bin:/bin:/sbin

      /usr/bin/nc -z -G 3 ${lib.escapeShellArg cfg.smbServerHost} 445 >/dev/null 2>&1 || exit 0
      /usr/bin/security find-internet-password ${smbArgs} >/dev/null 2>&1 || exit 0
      /usr/bin/security find-generic-password ${resticArgs name} >/dev/null 2>&1 || exit 0

      cacheDir=${lib.escapeShellArg "${user.home}/Library/Caches/nas-backups"}
      mkdir -p "$cacheDir"
      mnt=$(mktemp -d "$cacheDir/mnt.XXXXXX")
      filesFrom=$(mktemp "$cacheDir/files.XXXXXX")
      mounted=0

      cleanup() {
        ${lib.optionalString (job.backupCleanupCommand != null) "${job.backupCleanupCommand} || true"}
        [ "$mounted" -eq 1 ] && { /sbin/umount "$mnt" 2>/dev/null || /usr/sbin/diskutil unmount "$mnt" 2>/dev/null || true; }
        rmdir -- "$mnt" 2>/dev/null || true
        rm -f -- "$filesFrom"
      }
      trap cleanup EXIT

      ${lib.optionalString (job.backupPrepareCommand != null) job.backupPrepareCommand}
      for p in ${lib.escapeShellArgs job.paths}; do
        if [ -e "$p" ]; then printf '%s\n' "$p" >> "$filesFrom"; fi
      done
      [ -s "$filesFrom" ] || exit 0

      /sbin/mount_smbfs -N ${lib.escapeShellArg "//${lib.escapeURL cfg.smbAccount}@${cfg.smbServerHost}/${lib.escapeURL cfg.smbShare}"} "$mnt"
      mounted=1

      export RESTIC_REPOSITORY="$mnt/"${lib.escapeShellArg "${hostName}/restic"}
      export RESTIC_PASSWORD_COMMAND=${lib.escapeShellArg "/usr/bin/security find-generic-password ${resticArgs name} -w"}
      export RESTIC_CACHE_DIR="$cacheDir/restic"

      catRc=0; restic cat config >/dev/null 2>&1 || catRc=$?
      if [ "$catRc" -eq 10 ]; then restic init; elif [ "$catRc" -ne 0 ]; then exit "$catRc"; fi

      backupRc=0
      restic backup ${lib.escapeShellArgs job.extraBackupArgs} \
        ${lib.escapeShellArgs (map (pattern: "--exclude=${pattern}") job.exclude)} \
        --files-from "$filesFrom" || backupRc=$?
      [ "$backupRc" -eq 0 ] || [ "$backupRc" -eq 3 ] || exit "$backupRc"

      restic forget --prune ${lib.escapeShellArgs (lib.concatMap (lib.splitString " ") job.pruneOpts)}
    '';

  jobModule = lib.types.submodule {
    options = {
      encryptionKeyFile = lib.mkOption { type = lib.types.path; };
      paths = lib.mkOption {
        type = lib.types.listOf lib.types.nonEmptyStr;
        default = [ ];
      };
      exclude = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
      };
      extraBackupArgs = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
      };
      backupPrepareCommand = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
      };
      backupCleanupCommand = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
      };
      intervalSeconds = lib.mkOption {
        type = lib.types.ints.positive;
        default = 3600;
      };
      pruneOpts = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "--keep-daily 14"
          "--keep-weekly 8"
          "--keep-monthly 12"
        ];
      };
    };
  };
in
{
  jobsType = lib.types.attrsOf jobModule;

  config = lib.mkIf (cfg.jobs != { }) {
    environment.systemPackages = [ pkgs.restic ];
    system.activationScripts.postActivation.text = lib.mkOrder 910 ''
      echo >&2 "Installing NAS backup credentials..."
      ${asUser} ${installCredentials} || exit 1
    '';
    launchd.user.agents = lib.mapAttrs' (
      name: job:
      lib.nameValuePair "nas-backups-${name}" {
        command = "${mkJobScript name job}";
        serviceConfig = {
          StartInterval = job.intervalSeconds;
          ProcessType = "Background";
          LowPriorityIO = true;
        };
      }
    ) cfg.jobs;
  };
}
