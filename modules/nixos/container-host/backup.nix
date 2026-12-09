{
  config,
  lib,
  pkgs,
  ...
}:
let
  backedUpContainers = lib.filterAttrs (
    _: container: container.backup.paths != [ ]
  ) config.containers;
  anchor =
    container: pattern:
    if lib.hasPrefix "/" pattern then "${container.persistence.directory}${pattern}" else pattern;
in
{
  imports = [ ../nas-backups ];

  options.containers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options.backup = {
          paths = lib.mkOption {
            type = lib.types.listOf lib.types.nonEmptyStr;
            default = [ ];
            description = "Absolute guest paths inside persisted directories to back up to the NAS.";
          };
          exclude = lib.mkOption {
            type = lib.types.listOf lib.types.nonEmptyStr;
            default = [ ];
            description = ''
              Guest paths or restic exclude patterns to omit from backups.
              Paths starting with `/` are anchored to the container's persistence directory.
            '';
          };
          sqlite = lib.mkOption {
            type = lib.types.listOf lib.types.nonEmptyStr;
            default = [ ];
            description = "Absolute guest SQLite paths (with optional * wildcards) to snapshot online.";
          };
        };
      }
    );
  };

  config = lib.mkIf (config.boot.enableContainers && backedUpContainers != { }) {
    assertions = lib.mapAttrsToList (name: container: {
      assertion = container.persistence.directory != null;
      message = "containers.${name}.backup requires persistence.directory to be set.";
    }) backedUpContainers;

    services.nas-backups.jobs = lib.mapAttrs (
      name: container:
      let
        exclude = map (anchor container) container.backup.exclude;
        root = container.persistence.directory;
        stage = "/run/restic-backups-${name}/sqlite";
        databases = container.backup.sqlite;
        shellGlob =
          pattern: lib.concatStringsSep "*" (map lib.escapeShellArg (lib.splitString "*" pattern));
      in
      {
        paths =
          map (path: "${root}${path}") container.backup.paths ++ lib.optional (databases != [ ]) stage;
        exclude =
          exclude
          ++ lib.concatMap (
            db:
            map (suffix: "${root}${db}${suffix}") [
              ""
              "-wal"
              "-shm"
              "-journal"
            ]
          ) databases;
        backupPrepareCommand = lib.mkIf (databases != [ ]) ''
          set -e
          mkdir -p -- ${lib.escapeShellArg stage}
          for db in ${lib.concatMapStringsSep " " (db: shellGlob "${root}${db}") databases}; do
            [ -f "$db" ] && [ ! -L "$db" ] || continue
            for pattern in ${lib.escapeShellArgs exclude}; do
              case "$db/" in $pattern/*) continue 2 ;; esac
            done
            dst=${lib.escapeShellArg stage}"''${db#${lib.escapeShellArg root}}"
            mkdir -p -- "$(dirname -- "$dst")"
            (
              cd -- "$(dirname -- "$dst")"
              ${lib.getExe pkgs.sqlite} -bail -readonly "$db" ".timeout 30000" ".backup .snapshot"
              mv -- .snapshot "$dst"
            )
          done
        '';
      }
    ) (lib.filterAttrs (_: container: container.persistence.directory != null) backedUpContainers);
  };
}
