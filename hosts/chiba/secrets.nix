{
  config,
  ...
}:
{
  age.secrets = {
    nas-backup-creds.rekeyFile = ../../secrets/shared/nas-backup-creds.age;
    restic-password.rekeyFile = ../../secrets/shared/restic-password.age;
    caddy-environment = {
      rekeyFile = ../../secrets/chiba/caddy-environment.age;
      path = "${config.age.secretsMountPoint}/services/coredns/caddy.env";
      symlink = false;
    };
    fogline-environment = {
      rekeyFile = ../../secrets/chiba/fogline-environment.age;
      path = "${config.age.secretsMountPoint}/services/fogline/calendar.env";
      symlink = false;
    };
    pocket-id-encryption-key = {
      rekeyFile = ../../secrets/chiba/pocket-id-encryption-key.age;
      path = "${config.age.secretsMountPoint}/services/pocket-id/encryption-key";
      symlink = false;
    };
  };
}
