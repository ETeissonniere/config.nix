{ config, lib, ... }:
let
  paths =
    description:
    lib.mkOption {
      type = lib.types.listOf lib.types.nonEmptyStr;
      default = [ ];
      inherit description;
    };
  homes = lib.filterAttrs (_: user: user.home.persistence.enable or false) (
    config.home-manager.users or { }
  );
in
{
  options.persistence = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether a restart wipes everything outside the declared directories.
        Set by the platform that keeps them: ephemeral-root on a host, container-host for a guest.
      '';
    };
    directories = lib.mkOption {
      type = lib.types.listOf (
        lib.types.coercedTo lib.types.str (directory: { inherit directory; }) (
          lib.types.submodule {
            options = {
              directory = lib.mkOption {
                type = lib.types.nonEmptyStr;
                description = "Absolute path.";
              };
              user = lib.mkOption {
                type = lib.types.str;
                default = "root";
              };
              group = lib.mkOption {
                type = lib.types.str;
                default = "root";
              };
              mode = lib.mkOption {
                type = lib.types.str;
                default = "0755";
              };
            };
          }
        )
      );
      default = [ ];
      description = ''
        Directories that keep their contents across restarts.
        Hosts create them with the given owner and mode; in a container the service that uses one sets them.
      '';
    };
    users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.listOf (lib.types.strMatching "[^/].*"));
      default = { };
      description = "Per user, directories relative to home that keep their contents across restarts.";
    };
    backup = {
      subpaths = paths "Paths inside persisted directories to back up instead of their whole directory.";
      exclude = paths "Paths or restic exclude patterns to leave out of backups.";
      sqlite = paths "SQLite databases, with optional * wildcards, to snapshot online before backups.";
    };
  };

  config.persistence = {
    users = lib.mapAttrs (_: user: user.home.persistence.directories) homes;
    backup = lib.genAttrs [ "subpaths" "exclude" "sqlite" ] (
      list:
      lib.concatMap (
        user: map (path: "${user.home.homeDirectory}/${path}") user.home.persistence.backup.${list}
      ) (lib.attrValues homes)
    );
  };
}
