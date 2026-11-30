{ config, lib, ... }:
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
      # Patterns matching only a top-level dropped directory are redundant unless a parent is included.
      excludes = lib.filter (
        pattern: !(lib.elem pattern dropped && !(lib.any (dir: lib.hasPrefix "${dir}/" pattern) included))
      ) container.backup.exclude;
    in
    {
      paths = map (dir: "${container.persistence.directory}${dir}") included;
      exclude = map (
        pattern:
        if lib.hasPrefix "/" pattern then "${container.persistence.directory}${pattern}" else pattern
      ) excludes;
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
          assertion = container.persistence.directory == null || (resolveBackup container).paths != [ ];
          message = "containers.${name}.backup has no persisted directories left to back up.";
        }
      ]) backedUpContainers
    );

    services.nas-backups.jobs = lib.mapAttrs (
      name: container:
      let
        resolved = resolveBackup container;
      in
      {
        inherit (resolved) paths exclude;
        stopService = lib.mkIf container.backup.stopWhileCopying "container@${name}.service";
      }
    ) (lib.filterAttrs (_: container: container.persistence.directory != null) backedUpContainers);
  };
}
