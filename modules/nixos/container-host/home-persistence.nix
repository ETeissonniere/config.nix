{ lib, ... }:
let
  ephemeralHomes =
    guest: lib.filterAttrs (_: user: user.home.persistence.enable) (guest.home-manager.users or { });
  # Absolute guest paths for one of each ephemeral home's home.persistence lists.
  declared =
    guest: list:
    lib.concatLists (
      lib.mapAttrsToList (_: user: map (path: "${user.home.homeDirectory}/${path}") (list user)) (
        ephemeralHomes guest
      )
    );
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
          config = lib.mkIf (config.persistence.directory != null) {
            persistence.directories = declared guest (user: user.home.persistence.directories);
            backup = {
              subpaths = declared guest (user: user.home.persistence.backup.paths);
              exclude = declared guest (user: user.home.persistence.backup.exclude);
              sqlite = declared guest (user: user.home.persistence.backup.sqlite);
            };
            config =
              { config, ... }:
              {
                # nspawn creates the missing parents of bind mounts as root, which locks the user out of them.
                systemd.tmpfiles.rules = lib.concatLists (
                  lib.mapAttrsToList (
                    name: user:
                    let
                      parents =
                        directory:
                        let
                          components = lib.init (lib.splitString "/" directory);
                        in
                        lib.genList (n: lib.concatStringsSep "/" (lib.take (n + 1) components)) (lib.length components);
                      group = config.users.users.${name}.group;
                    in
                    map (parent: "d ${user.home.homeDirectory}/${parent} 0755 ${name} ${group} -") (
                      lib.unique (lib.concatMap parents user.home.persistence.directories)
                    )
                  ) (ephemeralHomes config)
                );
              };
          };
        }
      )
    );
  };
}
