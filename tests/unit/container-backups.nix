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
      # Persisted /var/log, /tmp, /var/tmp and the excluded ~/.ssh and fish history are left out; .t3 and .gemini only through their listed subpaths.
      straylight.slopcannon = {
        paths = [
          "/data/slopcannon/var/lib/nixos"
          "${home}/.claude"
          "${home}/.codex"
          "${home}/.t3/userdata"
          "${home}/.gemini/antigravity-cli"
          "${home}/.config"
          "${home}/Developer"
          "/data/slopcannon/etc/ssh"
          "/run/restic-backups-slopcannon/sqlite"
        ];
        stopService = null;
      };
    };
  };

  testLiveBackupSkipsCredentialsSnapshottedDatabasesAndBuildOutput = {
    expr = lib.subtractLists slopcannon.exclude [
      "${home}/.ssh"
      "${home}/.codex/auth.json"
      "${home}/.codex/*.sqlite"
      "${home}/.codex/*.sqlite-wal"
      "${home}/.codex/*.sqlite-shm"
      "${home}/.codex/*.sqlite-journal"
      "${home}/Developer/**/node_modules"
      "${home}/Developer/**/target"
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
