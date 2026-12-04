{ config, ... }:
{
  age.secrets = {
    nas-backup-creds.rekeyFile = ../../secrets/shared/nas-backup-creds.age;
    restic-password.rekeyFile = ../../secrets/shared/restic-password.age;
    # Used by the host's Caddy; renaming needs a rekey, as ciphertext is stored by secret name.
    slopkiddy-caddy-environment.rekeyFile = ../../secrets/straylight/slopkiddy-caddy-environment.age;
    webui-environment = {
      rekeyFile = ../../secrets/straylight/webui-environment.age;
      path = "${config.age.secretsMountPoint}/services/slopkiddy/webui-environment";
      symlink = false;
    };
  };
}
