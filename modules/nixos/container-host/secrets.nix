{ config, lib, ... }:
let
  secretDirectory = container: dirOf (lib.head container.secrets).path;
  hostSecretPathsUnder =
    directory:
    lib.filter (lib.hasPrefix "${directory}/") (
      lib.mapAttrsToList (_: secret: secret.path) (config.age.secrets or { })
    );
in
{
  options.containers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { config, ... }:
        {
          options.secrets = lib.mkOption {
            type = lib.types.listOf lib.types.attrs;
            default = [ ];
            description = ''
              agenix secrets (entries of `age.secrets`) to expose read-only at
              /run/secrets/<file name>. They must share one host directory.
            '';
          };

          config.extraFlags = lib.mkIf (config.secrets != [ ]) (
            lib.mkAfter [
              # ID mapping keeps root-owned secret files readable under privateUsers=pick.
              (
                "--bind-ro=${secretDirectory config}:/run/secrets"
                + lib.optionalString (config.privateUsers != "no") ":idmap"
              )
            ]
          );
        }
      )
    );
  };

  config.assertions = lib.concatLists (
    lib.mapAttrsToList (name: container: [
      {
        assertion = lib.all (secret: dirOf secret.path == secretDirectory container) container.secrets;
        message = "containers.${name}.secrets must share one host directory, which is bound whole.";
      }
      {
        assertion =
          lib.subtractLists (map (secret: secret.path) container.secrets) (
            hostSecretPathsUnder (secretDirectory container)
          ) == [ ];
        message = "containers.${name}.secrets binds ${secretDirectory container}, which also holds host secrets it does not list.";
      }
      {
        # agenix's default symlinks point into the host's secrets directory, which the guest cannot see.
        assertion = lib.all (secret: !(secret.symlink or false)) container.secrets;
        message = "containers.${name}.secrets must set symlink = false.";
      }
    ]) (lib.filterAttrs (_: container: container.secrets != [ ]) config.containers)
  );
}
