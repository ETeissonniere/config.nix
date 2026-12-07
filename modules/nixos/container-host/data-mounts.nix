{ config, lib, ... }:
{
  options.containers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { config, ... }:
        {
          options.dataMounts = lib.mkOption {
            default = { };
            example = {
              "/media".hostPath = "/tank/media";
            };
            description = ''
              Host directories mounted in the guest, by guest path. Unlike `bindMounts`,
              files keep the guest's user and group IDs on disk, so guests that declare
              the same IDs can share a directory. The container waits for the host path
              to be mounted.
            '';
            type = lib.types.attrsOf (
              lib.types.submodule {
                options = {
                  hostPath = lib.mkOption { type = lib.types.path; };
                  isReadOnly = lib.mkOption {
                    type = lib.types.bool;
                    default = false;
                  };
                };
              }
            );
          };

          config.extraFlags = lib.mapAttrsToList (
            guestPath: mount:
            "--bind${lib.optionalString mount.isReadOnly "-ro"}=${mount.hostPath}:${guestPath}"
            + lib.optionalString (config.privateUsers != "no") ":idmap"
          ) config.dataMounts;
        }
      )
    );
  };

  config.systemd.services = lib.mapAttrs' (
    name: container:
    lib.nameValuePair "container@${name}" {
      unitConfig.RequiresMountsFor = lib.mapAttrsToList (_: mount: mount.hostPath) container.dataMounts;
    }
  ) (lib.filterAttrs (_: container: container.dataMounts != { }) config.containers);
}
