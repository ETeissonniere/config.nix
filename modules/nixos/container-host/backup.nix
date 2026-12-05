{
  config,
  lib,
  pkgs,
  ...
}:
let
  transientDirs = [
    "/tmp"
    "/var/tmp"
    "/var/log"
  ];
  isTransient =
    dir: lib.any (transient: dir == transient || lib.hasPrefix "${transient}/" dir) transientDirs;
  backedUpContainers = lib.filterAttrs (_: container: container.backup.enable) config.containers;
  resolveBackup =
    container:
    let
      persisted = lib.unique container.persistence.directories;
      dropped = lib.filter (dir: isTransient dir || lib.elem dir container.backup.exclude) persisted;
      included = lib.filter (dir: !(lib.elem dir dropped)) persisted;
      selected = lib.concatMap (
        dir:
        let
          subpaths = lib.filter (lib.hasPrefix "${dir}/") container.backup.subpaths;
        in
        if subpaths == [ ] then [ dir ] else subpaths
      ) included;
    in
    {
      inherit included;
      paths = map (path: "${container.persistence.directory}${path}") selected;
      exclude = map (
        pattern:
        if lib.hasPrefix "/" pattern then "${container.persistence.directory}${pattern}" else pattern
      ) container.backup.exclude;
    };
in
{
  imports = [ ../nas-backups ];

  options.containers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options.backup = {
          enable = lib.mkEnableOption "NAS backups of this container's persistent state";
          exclude = lib.mkOption {
            type = lib.types.listOf lib.types.nonEmptyStr;
            default = [ ];
            description = ''
              Guest paths or restic exclude patterns to omit from backups.
              Paths starting with `/` are anchored to the container's persistence directory.
            '';
          };
          subpaths = lib.mkOption {
            type = lib.types.listOf lib.types.nonEmptyStr;
            default = [ ];
            description = ''
              Absolute guest paths inside persisted directories to back up.
              A persisted directory containing any of them is backed up only through them; others stay whole.
            '';
          };
          sqlite = lib.mkOption {
            type = lib.types.listOf lib.types.nonEmptyStr;
            default = [ ];
            description = "Absolute guest SQLite paths (with optional * wildcards) to snapshot online.";
          };
          stopWhileCopying = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = ''
              Stop the container while copying its persisted state to staging, then restart it before uploading.
              Use for stateful services (such as SQLite databases) that can tolerate a brief nightly restart.
            '';
          };
        };
      }
    );
  };

  config = lib.mkIf (config.boot.enableContainers && backedUpContainers != { }) {
    assertions = lib.concatLists (
      lib.mapAttrsToList (name: container: [
        {
          assertion = container.persistence.directory != null;
          message = "containers.${name}.backup requires persistence.directory to be set.";
        }
        {
          assertion = !container.backup.stopWhileCopying || container.backup.sqlite == [ ];
          message = "containers.${name}.backup.sqlite is only for live backups.";
        }
        {
          assertion = container.persistence.directory == null || (resolveBackup container).paths != [ ];
          message = "containers.${name}.backup has no persisted directories left to back up.";
        }
        {
          assertion =
            container.persistence.directory == null
            || lib.all (
              subpath: lib.any (dir: lib.hasPrefix "${dir}/" subpath) (resolveBackup container).included
            ) container.backup.subpaths;
          message = "containers.${name}.backup.subpaths must lie inside backed-up persisted directories.";
        }
      ]) backedUpContainers
    );

    services.nas-backups.jobs = lib.mapAttrs (
      name: container:
      let
        resolved = resolveBackup container;
        root = container.persistence.directory;
        stage = "/run/restic-backups-${name}/sqlite";
        databases = container.backup.sqlite;
        shellGlob =
          pattern: lib.concatStringsSep "*" (map lib.escapeShellArg (lib.splitString "*" pattern));
      in
      {
        paths = resolved.paths ++ lib.optional (databases != [ ]) stage;
        exclude =
          resolved.exclude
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
            for pattern in ${lib.escapeShellArgs resolved.exclude}; do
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
        stopService = lib.mkIf container.backup.stopWhileCopying "container@${name}.service";
      }
    ) (lib.filterAttrs (_: container: container.persistence.directory != null) backedUpContainers);
  };
}
