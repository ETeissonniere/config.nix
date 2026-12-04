{ config, lib, ... }:
let
  secretDirectory = container: dirOf (lib.head container.secrets).path;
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
              /run/secrets/<file name>. They must share one host directory,
              other than agenix's shared secrets directory.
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
        assertion = secretDirectory container != (config.age.secretsDir or null);
        message = "containers.${name}.secrets must not live in ${config.age.secretsDir}, which would expose every host secret; give them a dedicated path under age.secretsMountPoint.";
      }
    ]) (lib.filterAttrs (_: container: container.secrets != [ ]) config.containers)
  );
}
