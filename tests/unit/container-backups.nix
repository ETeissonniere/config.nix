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
      # Dixie keeps its guests on snapshotted datasets instead.
      dixie = { };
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

  # A container deletes the data of a directory that leaves this list the next time it starts.
  testEachContainerKeepsTheStateItsGuestDeclares = {
    expr = lib.mapAttrs (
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
      chiba = {
        coredns = [ "/var/lib/caddy" ];
        pocket-id = [ "/var/lib/pocket-id" ];
        tailscale = [ "/var/lib/tailscale" ];
      };
      dixie = {
        books = [
          "/var/lib/grimmory"
          "/var/lib/mysql"
        ];
        files = [ "/var/lib/files" ];
        git = [ "/var/lib/forgejo" ];
        media = [
          "/var/lib/bazarr"
          "/var/lib/prowlarr"
          "/var/lib/qBittorrent"
          "/var/lib/radarr"
          "/var/lib/recyclarr"
          "/var/lib/shelfmark"
          "/var/lib/sonarr"
        ];
        photos = [
          "/var/cache/immich"
          "/var/lib/postgresql"
          "/data/encoded-video"
          "/data/thumbs"
        ];
        watch = [
          "/var/cache/jellyfin"
          "/var/lib/jellyfin"
        ];
      };
      straylight = {
        slopkiddy = [
          "/var/lib/open-webui"
          "/var/lib/slopkiddy"
        ];
        slopcannon = [
          "/home"
          "/etc/ssh"
          "/var/log"
        ];
      };
    };
  };

  testLiveBackupSkipsCredentialsAndTheDatabasesItSnapshots = {
    expr = lib.subtractLists slopcannon.exclude [
      "${home}/.claude/.credentials.json"
      "${home}/.config/gh/hosts.yml"
      "${home}/.t3/userdata/secrets"
      "${home}/.codex/auth.json"
      "antigravity-oauth-token"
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
