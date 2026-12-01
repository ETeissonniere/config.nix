{
  config,
  lib,
  pkgs,
  ...
}:
let
  # nspawn word-splits bind flags; tmpfiles also interprets whitespace and '%'.
  persistencePathType = lib.types.addCheck (lib.types.strMatching "/[A-Za-z0-9._+@/-]+") (
    path:
    let
      components = lib.tail (lib.splitString "/" path);
    in
    lib.all (component: component != "" && component != "." && component != "..") components
  );
  containersWithPersistence = lib.filterAttrs (
    _: container: container.persistence.directory != null
  ) config.containers;
in
{
  options.containers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { config, ... }:
        let
          persistence = config.persistence;
        in
        {
          options.persistence = {
            directory = lib.mkOption {
              type = lib.types.nullOr persistencePathType;
              default = null;
              description = "Host directory for persistent state; null disables persistence.";
            };
            directories = lib.mkOption {
              type = lib.types.listOf persistencePathType;
              default = [ ];
              description = ''
                Absolute container directories to preserve beneath the backing directory.
                Removing an entry deletes its data the next time the container starts.
              '';
            };
          };

          config = {
            extraFlags = lib.mkIf (persistence.directory != null) (
              map (
                directory:
                # ID mapping keeps ownership independent of privateUsers=pick.
                "--bind=${persistence.directory}${directory}:${directory}"
                + lib.optionalString (config.privateUsers != "no") ":idmap"
              ) (persistence.directories ++ [ "/etc/machine-id" ])
            );
            persistence.directories = lib.mkIf (persistence.directory != null) [
              # Keeps the user and group IDs that own persisted files stable.
              "/var/lib/nixos"
              # Wiped on every restart
              "/tmp"
              "/var/tmp"
            ];
            config = lib.mkIf (persistence.directory != null) (
              lib.mkMerge [
                (import ../tmp-on-disk)
                {
                  # The machine ID is already persisted; committing it fails on the
                  # bind mount, and the failed unit fails every in-place switch.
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
    assertions = lib.mapAttrsToList (name: container: {
      assertion = container.ephemeral;
      message = "containers.${name}.persistence requires ephemeral = true.";
    }) containersWithPersistence;

    systemd.tmpfiles.rules = lib.concatMap (
      container:
      let
        stateDirectory = container.persistence.directory;
      in
      [
        "d ${stateDirectory} 0700 root root -"
        "d ${stateDirectory}/etc 0755 root root -"
      ]
      ++ map (
        # The ':' prefix sets mode and ownership only on creation, so host
        # activations preserve permissions assigned by the guest service.
        directory: "d ${stateDirectory}${directory} :0755 :root :root -"
      ) container.persistence.directories
    ) (builtins.attrValues containersWithPersistence);

    systemd.services = lib.mapAttrs' (
      name: container:
      let
        stateDirectory = container.persistence.directory;
        record = "${stateDirectory}/.persisted-directories";
        # Host paths still handed to the guest; a dropped directory overlapping one is left alone.
        inUse =
          container.persistence.directories
          ++ [ "/etc/machine-id" ]
          ++ lib.concatMap (
            mount:
            lib.optional (lib.hasPrefix "${stateDirectory}/" (toString mount.hostPath)) (
              lib.removePrefix stateDirectory mount.hostPath
            )
          ) (builtins.attrValues container.bindMounts);
      in
      lib.nameValuePair "container@${name}" {
        unitConfig.RequiresMountsFor = [ stateDirectory ];
        # nspawn needs the persistent identity before the container's systemd starts.
        preStart = lib.mkBefore ''
          if [ ! -s ${stateDirectory}/etc/machine-id ]; then
            ${pkgs.systemd}/bin/systemd-id128 new > ${stateDirectory}/etc/machine-id
          fi

          # Directories dropped from persistence.directories lose their data. Only paths
          # recorded by an earlier start are candidates, so anything else kept in the
          # backing directory is never touched.
          if [ -e ${record} ]; then
            while IFS= read -r directory; do
              [[ $directory == /* ]] || continue
              for kept in ${lib.escapeShellArgs inUse}; do
                if [[ $kept/ == "$directory"/* || $directory/ == "$kept"/* ]]; then
                  continue 2
                fi
              done
              echo "Deleting ${stateDirectory}$directory: no longer persisted"
              ${pkgs.coreutils}/bin/rm -rf --one-file-system -- "${stateDirectory}$directory"
            done < ${record}
          fi
          printf '%s\n' ${lib.escapeShellArgs container.persistence.directories} > ${record}
        '';
      }
    ) containersWithPersistence;
  };
}
