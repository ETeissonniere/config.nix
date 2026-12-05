{ lib, ... }:
let
  ephemeralHomes =
    guest: lib.filterAttrs (_: user: user.home.persistence.enable) (guest.home-manager.users or { });
  declared =
    guest: select:
    lib.concatMap (
      user: map (path: "${user.home.homeDirectory}/${path}") (select user.home.persistence)
    ) (lib.attrValues (ephemeralHomes guest));
  parents =
    directory:
    let
      parent = dirOf directory;
    in
    lib.optionals (parent != ".") (parents parent ++ [ parent ]);
in
{
  options.containers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { config, ... }:
        {
          config = lib.mkIf (config.persistence.directory != null) {
            persistence.directories = declared config.config (persistence: persistence.directories);
            backup = lib.genAttrs [ "subpaths" "exclude" "sqlite" ] (
              list: declared config.config (persistence: persistence.backup.${list})
            );
            config =
              { config, ... }:
              {
                # nspawn creates the missing parents of bind mounts as root, which locks the user out of them.
                systemd.tmpfiles.rules = lib.concatLists (
                  lib.mapAttrsToList (
                    name: user:
                    map (
                      parent: "d ${user.home.homeDirectory}/${parent} 0755 ${name} ${config.users.users.${name}.group} -"
                    ) (lib.unique (lib.concatMap parents user.home.persistence.directories))
                  ) (ephemeralHomes config)
                );
              };
          };
        }
      )
    );
  };
}
