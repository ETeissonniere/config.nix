{ inputs }:
let
  lib = inputs.nixpkgs.lib;
  hosts = inputs.self.nixosConfigurations;
  slopcannon = hosts.straylight.config.services.restic.backups.slopcannon;
  home = "/data/slopcannon/home/${hosts.straylight.config.me.username}";
in
{
  testEachHostBacksUpItsContainersPersistedState = {
    expr = lib.mapAttrs (
      _: host:
      lib.mapAttrs (_: job: { inherit (job) paths stopService; }) host.config.services.restic.backups
    ) hosts;
    expected = {
      # Stopped while copying, so restic reads the staged copy.
      chiba.pocket-id = {
        paths = [ "/persist/backup-staging/pocket-id/persist/pocket-id/var/lib/pocket-id" ];
        stopService = "container@pocket-id.service";
      };
      # /home is persisted whole but backed up only through the listed paths.
      straylight.slopcannon = {
        paths = [
          "/data/slopcannon/var/lib/nixos"
          "${home}/.claude"
          "${home}/.claude.json"
          "${home}/.codex"
          "${home}/.config"
          "${home}/.gemini"
          "${home}/.t3/userdata"
          "/data/slopcannon/etc/ssh"
          "/run/restic-backups-slopcannon/sqlite"
        ];
        stopService = null;
      };
    };
  };

  testLiveBackupSkipsCredentialsAndTheDatabasesItSnapshots = {
    expr = lib.subtractLists slopcannon.exclude [
      "${home}/.claude/.credentials.json"
      "${home}/.config/gh/hosts.yml"
      "${home}/.t3/userdata/secrets"
      "${home}/.codex/auth.json"
      "${home}/.codex/*.sqlite"
      "${home}/.codex/*.sqlite-wal"
      "${home}/.codex/*.sqlite-shm"
      "${home}/.codex/*.sqlite-journal"
    ];
    expected = [ ];
  };

  testBackupsOfOneHostShareARepositoryButPruneOnlyTheirOwnSnapshots = {
    expr = {
      inherit (slopcannon) repository extraBackupArgs;
      prunesOwnTag = lib.elem "--tag slopcannon" slopcannon.pruneOpts;
    };
    expected = {
      repository = "/mnt/nas-backups/straylight/restic";
      extraBackupArgs = [
        "--retry-lock 30m"
        "--tag slopcannon"
      ];
      prunesOwnTag = true;
    };
  };
}
