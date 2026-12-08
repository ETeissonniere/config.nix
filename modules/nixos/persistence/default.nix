{ lib, ... }:
{
  options.persistence.directories = lib.mkOption {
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
      Directories that keep their contents across restarts, declared by the module that writes them.
      ephemeral-root keeps them on a host and container-host in a guest; elsewhere nothing is wiped.
      Owner and mode apply on hosts only. A guest must leave them at their defaults: the service that uses the directory sets them.
    '';
  };
}
