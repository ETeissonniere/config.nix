{
  config,
  lib,
  pkgs,
  ...
}:
let
  inStateDirectory =
    container: volume:
    container.stateDirectory != null && lib.hasPrefix "${container.stateDirectory}/" volume.hostPath;
in
{
  options.containers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { config, ... }:
        let
          state = config.stateDirectory;
        in
        {
          options = {
            volumes = lib.mkOption {
              type = lib.types.attrsOf (
                lib.types.coercedTo lib.types.externalPath (hostPath: { inherit hostPath; }) (
                  lib.types.submodule (
                    { name, ... }:
                    {
                      options = {
                        hostPath = lib.mkOption {
                          type = lib.types.externalPath;
                          default = "${state}${name}";
                          defaultText = "The same path under `stateDirectory`.";
                          description = "Host directory. One outside `stateDirectory` must already exist; the container waits for its filesystem.";
                        };
                        isReadOnly = lib.mkEnableOption "mounting the directory read-only";
                      };
                    }
                  )
                )
              );
              default = { };
              example = {
                "/var/lib/app" = "/data/app";
              };
              description = "Host directories mounted into the container, keyed by the path inside it. Everything else is discarded when the container stops.";
            };
            stateDirectory = lib.mkOption {
              type = lib.types.nullOr lib.types.externalPath;
              default = null;
              description = "Host directory for what every container with volumes needs: its machine ID, its user ID map, and /tmp and /var/tmp on disk.";
            };
          };

          config = {
            # Upstream bindMounts cannot map ownership outside /nix, which privateUsers=pick needs.
            extraFlags =
              lib.mapAttrsToList (
                guest: volume:
                "--bind${lib.optionalString volume.isReadOnly "-ro"}=${volume.hostPath}:${guest}:idmap"
              ) config.volumes
              ++ lib.optional (state != null) "--bind=${state}/etc/machine-id:/etc/machine-id:idmap";
            volumes = lib.mkIf (state != null) {
              # Keeps the user and group IDs that own files in volumes stable.
              "/var/lib/nixos" = { };
              # Wiped on every restart
              "/tmp" = { };
              "/var/tmp" = { };
            };
            config = lib.mkIf (state != null) (
              lib.mkMerge [
                (import ../tmp-on-disk)
                {
                  # The persisted machine ID is bind-mounted; committing it fails every in-place switch.
                  systemd.suppressedSystemUnits = [ "systemd-machine-id-commit.service" ];
                }
              ]
            );
          };
        }
      )
    );
  };

  config = lib.mkIf config.boot.enableContainers {
    systemd.tmpfiles.rules = lib.concatLists (
      lib.mapAttrsToList (
        _: container:
        lib.optionals (container.stateDirectory != null) [
          "d ${container.stateDirectory} 0700 root root -"
          "d ${container.stateDirectory}/etc 0755 root root -"
        ]
        # The ':' prefix sets mode and ownership only on creation, so host
        # activations preserve permissions assigned by the guest service.
        ++ map (volume: "d ${volume.hostPath} :0755 :root :root -") (
          lib.filter (inStateDirectory container) (lib.attrValues container.volumes)
        )
      ) config.containers
    );

    systemd.services = lib.mapAttrs' (
      name: container:
      let
        state = container.stateDirectory;
      in
      lib.nameValuePair "container@${name}" {
        unitConfig.RequiresMountsFor =
          lib.optional (state != null) state
          ++ map (volume: volume.hostPath) (
            lib.filter (volume: !inStateDirectory container volume) (lib.attrValues container.volumes)
          );
        # nspawn needs the persistent identity before the container's systemd starts.
        preStart = lib.mkIf (state != null) (
          lib.mkBefore ''
            if [ ! -s ${state}/etc/machine-id ]; then
              ${pkgs.systemd}/bin/systemd-id128 new > ${state}/etc/machine-id
            fi
          ''
        );
      }
    ) (lib.filterAttrs (_: container: container.volumes != { }) config.containers);
  };
}
