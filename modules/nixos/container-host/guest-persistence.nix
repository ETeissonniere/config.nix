{ lib, ... }:
let
  parents =
    directory:
    let
      parent = dirOf directory;
    in
    lib.optionals (parent != ".") (parents parent ++ [ parent ]);
  homeOwnership =
    { config, ... }:
    {
      # The host creates new persisted directories, and nspawn their missing parents, as root.
      systemd.tmpfiles.rules = lib.concatLists (
        lib.mapAttrsToList (
          name: directories:
          let
            user = config.users.users.${name};
            owner = "${name} ${user.group}";
          in
          map (parent: "d ${user.home}/${parent} 0755 ${owner} -") (
            lib.unique (lib.concatMap parents directories)
          )
          ++ map (directory: "d ${user.home}/${directory} :0700 ${owner} -") directories
        ) config.persistence.users
      );
    };
in
{
  options.containers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { config, ... }:
        let
          guest = config.config;
        in
        {
          config = {
            config = {
              imports = [
                ../persistence
                homeOwnership
              ];
              persistence.enable = config.persistence.directory != null;
            };
            # Sorted: reordered bind flags would restart the container.
            persistence.directories = lib.sort builtins.lessThan (
              map (entry: entry.directory) guest.persistence.directories
              ++ lib.concatLists (
                lib.mapAttrsToList (
                  name: map (directory: "${guest.users.users.${name}.home}/${directory}")
                ) guest.persistence.users
              )
            );
            backup = { inherit (guest.persistence.backup) subpaths exclude sqlite; };
          };
        }
      )
    );
  };
}
