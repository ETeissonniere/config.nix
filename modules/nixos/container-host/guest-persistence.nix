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
      systemd.tmpfiles.rules = lib.mkIf config.persistence.enable (
        lib.concatLists (
          lib.mapAttrsToList (
            name: directories:
            let
              user = config.users.users.${name};
              owner = "${name} ${user.group}";
            in
            map (parent: "d ${user.home}/${parent} 0755 ${owner} -") (
              lib.subtractLists directories (lib.unique (lib.concatMap parents directories))
            )
            ++ map (directory: "d ${user.home}/${directory} 0700 ${owner} -") directories
          ) config.persistence.users
        )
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
          persisted = config.persistence.directory != null;
        in
        {
          config = {
            config = {
              imports = [
                ../persistence
                homeOwnership
              ];
              persistence.enable = persisted;
            };
            # Sorted: reordered bind flags would restart the container.
            persistence.directories = lib.mkIf persisted (
              lib.sort builtins.lessThan (
                lib.unique (
                  map (entry: entry.directory) guest.persistence.directories
                  ++ lib.concatLists (
                    lib.mapAttrsToList (
                      name: map (directory: "${guest.users.users.${name}.home}/${directory}")
                    ) guest.persistence.users
                  )
                )
              )
            );
            backup = lib.mkIf persisted { inherit (guest.persistence.backup) subpaths exclude sqlite; };
          };
        }
      )
    );
  };
}
