{ config, lib, ... }:
let
  secretDirectory = name: "${config.age.secretsMountPoint}/containers/${name}";
  secretName =
    source: lib.removeSuffix ".age" (builtins.unsafeDiscardStringContext (baseNameOf source));
in
{
  options.containers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { name, config, ... }:
        {
          options.secrets = lib.mkOption {
            type = lib.types.attrsOf lib.types.path;
            default = { };
            example = lib.literalExpression ''{ "caddy.env" = inputs.self.lib.secrets.chiba.caddy-environment; }'';
            description = ''
              Files to expose read-only at /run/secrets/<file name>, each mapped
              to an encrypted secret file from `inputs.self.lib.secrets`. The
              secret is declared under that file's base name without `.age`, and
              decrypted into a directory only this container sees.
            '';
          };

          config.extraFlags = lib.mkIf (config.secrets != { }) (
            lib.mkAfter [
              (
                "--bind-ro=${secretDirectory name}:/run/secrets"
                + lib.optionalString (config.privateUsers != "no") ":idmap"
              )
            ]
          );
        }
      )
    );
  };

  config = {
    age.secrets = lib.mkMerge (
      lib.mapAttrsToList (
        name: container:
        lib.mapAttrs' (
          file: source:
          lib.nameValuePair (secretName source) {
            rekeyFile = source;
            path = "${secretDirectory name}/${file}";
            # agenix's default symlink points into the host's secrets directory, which the guest cannot see.
            symlink = false;
          }
        ) container.secrets
      ) config.containers
    );

    # The bind is the same whatever a secret holds, so only this makes a changed secret restart its container.
    systemd.services = lib.mapAttrs' (
      name: container:
      lib.nameValuePair "container@${name}" {
        restartTriggers = lib.mapAttrsToList (
          file: source: "${file}=${config.age.secrets.${secretName source}.file}"
        ) container.secrets;
      }
    ) (lib.filterAttrs (_: container: container.secrets != { }) config.containers);
  };
}
