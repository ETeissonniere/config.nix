{
  config,
  lib,
  options,
  ...
}:
let
  hostConfig = config;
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
              to an encrypted secret file from `inputs.self.lib.secrets`. The
              secret is declared under that file's base name without `.age`, and
              decrypted into a directory only this container sees.
            '';
          };

          options.secretRestartTriggers = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            internal = true;
            readOnly = true;
            description = "Each guest file with the decrypted file behind it, so a change restarts the container.";
          };
          config.secretRestartTriggers = lib.mapAttrsToList (
            file: source: "${file}=${hostConfig.age.secrets.${secretName source}.file}"
          ) config.secrets;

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
          lib.concatLists (
            lib.mapAttrsToList (file: source: [
              {
                assertion = builtins.match "[A-Za-z0-9_][A-Za-z0-9._-]*" file != null;
                message = "containers.${name}.secrets.\"${file}\" must be a plain file name.";
              }
              {
                assertion =
                  lib.hasSuffix ".age" (baseNameOf source)
                  && builtins.match "[0-9a-z]{32}-.*" (secretName source) == null;
                message = "containers.${name}.secrets.\"${file}\" must be an .age file from inputs.self.lib.secrets, not a copy in the store.";
              }
            ]) container.secrets
          )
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
