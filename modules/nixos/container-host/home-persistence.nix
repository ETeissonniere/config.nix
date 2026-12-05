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
                # The host creates new persisted directories, and nspawn their missing parents, as root.
                systemd.tmpfiles.rules = lib.concatLists (
                  lib.mapAttrsToList (
                    name: user:
                    let
                      owner = "${name} ${config.users.users.${name}.group}";
                      path = directory: "${user.home.homeDirectory}/${directory}";
                      directories = user.home.persistence.directories;
                    in
                    map (parent: "d ${path parent} 0755 ${owner} -") (lib.unique (lib.concatMap parents directories))
                    ++ map (directory: "d ${path directory} :0700 ${owner} -") directories
                  ) (ephemeralHomes config)
                );
              };
          };
        }
      )
    );
  };
}
