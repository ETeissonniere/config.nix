{
  config,
  lib,
  ...
}:
{
  age.secrets = {
    nas-backup-creds = lib.mkIf config.services.agent-backups.enable {
      rekeyFile = ../../secrets/straylight/nas-backup-creds.age;
    };
    restic-password = lib.mkIf config.services.agent-backups.enable {
      rekeyFile = ../../secrets/straylight/restic-password.age;
    };
    # Straylight's Cloudflare token, decrypted again so slopcannon gets none of slopkiddy's secrets.
    slopcannon-caddy-environment = {
      rekeyFile = ../../secrets/straylight/slopkiddy-caddy-environment.age;
      path = "${config.age.secretsMountPoint}/services/slopcannon/slopcannon-caddy-environment";
      symlink = false;
    };
  }
  //
    lib.genAttrs
      [
        "webui-environment"
        "slopkiddy-caddy-environment"
      ]
      (name: {
        rekeyFile = ../../secrets + "/straylight/${name}.age";
        path = "${config.age.secretsMountPoint}/services/slopkiddy/${name}";
        symlink = false;
      });
}
