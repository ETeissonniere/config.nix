{
  config,
  lib,
  options,
  ...
}:
let
  secretDirectory = name: "${config.age.secretsMountPoint}/containers/${name}";
  # agenix-rekey names each rekeyed file after its secret, so the name must stay the source file's.
  secretName =
    source: lib.removeSuffix ".age" (builtins.unsafeDiscardStringContext (baseNameOf source));
  claimedSecrets = lib.concatMap (container: map secretName (lib.attrValues container.secrets)) (
    lib.attrValues config.containers
  );
  secretsClaimedTwice = lib.unique (
    lib.filter (secret: lib.count (claimed: claimed == secret) claimedSecrets > 1) claimedSecrets
  );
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
              to an encrypted secret file, usually from `inputs.self.lib.secrets`.
              The secret is declared under the file's name and decrypted into a
              directory only this container sees.
            '';
          };

          config.extraFlags = lib.mkIf (config.secrets != { }) (
            lib.mkAfter [
              # ID mapping keeps root-owned secret files readable under privateUsers=pick.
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
    assertions =
      map (secret: {
        assertion = false;
        message = "containers.*.secrets: ${secret} is claimed more than once, but a secret has one path, so it can be only one file of one container.";
      }) secretsClaimedTwice
      ++ lib.concatLists (
        lib.mapAttrsToList (
          name: container:
          map (file: {
            assertion = builtins.match "[A-Za-z0-9_][A-Za-z0-9._-]*" file != null;
            message = "containers.${name}.secrets.\"${file}\" must be a plain file name.";
          }) (lib.attrNames container.secrets)
        ) config.containers
      );
  }
  // lib.optionalAttrs (options ? age) {
    age.secrets = lib.mkMerge (
      lib.mapAttrsToList (
        name: container:
        lib.mapAttrs' (
          file: source:
          lib.nameValuePair (secretName source) (
            {
              path = "${secretDirectory name}/${file}";
              # agenix's default symlink points into the host's secrets directory, which the guest cannot see.
              symlink = false;
            }
            // (if options ? age.rekey then { rekeyFile = source; } else { file = source; })
          )
        ) container.secrets
      ) config.containers
    );
  };
}
