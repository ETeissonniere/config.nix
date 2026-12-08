{ config, lib, ... }:
let
  isRootOwnedDefault = entry: entry.user == "root" && entry.group == "root" && entry.mode == "0755";
in
{
  options.containers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { config, ... }:
        {
          config = {
            config.imports = [ ../persistence ];
            persistence.directories = lib.mkIf (config.persistence.directory != null) (
              lib.unique (map (entry: entry.directory) config.config.persistence.directories)
            );
          };
        }
      )
    );
  };

  config.assertions = lib.concatLists (
    lib.mapAttrsToList (name: container: [
      {
        assertion = lib.all isRootOwnedDefault container.config.persistence.directories;
        message = "containers.${name}: a guest must leave the owner and mode of persistence.directories at their defaults.";
      }
      {
        assertion =
          container.persistence.directory != null || container.config.persistence.directories == [ ];
        message = "containers.${name}: the guest declares persistence.directories, which are wiped at every start unless persistence.directory is set.";
      }
    ]) config.containers
  );
}
