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
            # Sorted: reordered bind flags would restart the container.
            persistence.directories = lib.mkIf (config.persistence.directory != null) (
              lib.sort builtins.lessThan (
                lib.unique (map (entry: entry.directory) config.config.persistence.directories)
              )
            );
          };
        }
      )
    );
  };

  config.assertions = lib.mapAttrsToList (name: container: {
    assertion = lib.all isRootOwnedDefault container.config.persistence.directories;
    message = "containers.${name}: persistence.directories owner and mode apply on hosts only.";
  }) config.containers;
}
