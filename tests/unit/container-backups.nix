{ inputs }:
let
  lib = inputs.nixpkgs.lib;
  hosts = inputs.self.nixosConfigurations;
  slopcannon = hosts.straylight.config.services.restic.backups.slopcannon;
  inherit (hosts.straylight.config.me) username;
  home = "/data/slopcannon/home/${username}";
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
      straylight.slopcannon = {
        paths = [
          "/data/slopcannon/var/lib/nixos"
          "/data/slopcannon/etc/ssh"
          "${home}/.claude"
          "${home}/.codex"
          "${home}/.config"
          "${home}/.gemini/antigravity-cli"
          "${home}/.t3/userdata"
          "${home}/Developer"
          "/run/restic-backups-slopcannon/sqlite"
        ];
        stopService = null;
      };
    };
  };

  # A container deletes the data of a directory that leaves this list the next time it starts.
  testEachContainerKeepsTheStateItsGuestDeclares = {
    expr = lib.concatMapAttrs (
      _: host:
      lib.mapAttrs (
        _: container:
        lib.subtractLists [
          "/var/lib/nixos"
          "/tmp"
          "/var/tmp"
        ] container.persistence.directories
      ) host.config.containers
    ) hosts;
    expected = {
      coredns = [ "/var/lib/caddy" ];
      pocket-id = [ "/var/lib/pocket-id" ];
      tailscale = [ "/var/lib/tailscale" ];
      slopkiddy = [
        "/var/lib/open-webui"
        "/var/lib/slopkiddy"
      ];
      slopcannon = [
        "/etc/ssh"
        "/home/${username}/.claude"
        "/home/${username}/.codex"
        "/home/${username}/.config"
        "/home/${username}/.gemini"
        "/home/${username}/.local/share/fish"
        "/home/${username}/.ssh"
        "/home/${username}/.t3"
        "/home/${username}/Developer"
        "/var/log"
      ];
    };
  };

  testEphemeralRootHostsKeepTheStateTheirModulesDeclare = {
    expr = lib.mapAttrs (
      _: host:
      let
        kept = host.config.preservation.preserveAt."/persist";
      in
      {
        system = map (entry: entry.directory) kept.directories;
        home = map (
          entry: lib.removePrefix "/home/${username}/" entry.directory
        ) kept.users.${username}.directories;
      }
    ) hosts;
    expected =
      let
        system = [
          "/etc/ssh"
          "/var/lib/nixos"
          "/var/lib/systemd/timers"
          "/var/log"
          "/tmp"
          "/var/tmp"
        ];
        home = [
          ".local/share/fish"
          ".cache"
          ".local/share"
          ".local"
        ];
      in
      {
        chiba = {
          system = system ++ [ "/var/lib/caddy" ];
          inherit home;
        };
        straylight = {
          system = system ++ [
            "/var/lib/sbctl"
            "/var/lib/caddy"
          ];
          inherit home;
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
