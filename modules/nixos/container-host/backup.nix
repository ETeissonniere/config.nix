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
    services.nas-backups.jobs = lib.mapAttrs (
      name: container:
      let
        inherit (container.backup) exclude;
        stage = "/run/restic-backups-${name}/sqlite";
        databases = container.backup.sqlite;
        shellGlob =
          pattern: lib.concatStringsSep "*" (map lib.escapeShellArg (lib.splitString "*" pattern));
      in
      {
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
