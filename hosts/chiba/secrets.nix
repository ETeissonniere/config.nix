{
  age.secrets = {
    nas-backup-creds.rekeyFile = ../../secrets/shared/nas-backup-creds.age;
    restic-password.rekeyFile = ../../secrets/shared/restic-password.age;
    caddy-environment.rekeyFile = ../../secrets/chiba/caddy-environment.age;
    fogline-environment.rekeyFile = ../../secrets/chiba/fogline-environment.age;
    pocket-id-encryption-key.rekeyFile = ../../secrets/chiba/pocket-id-encryption-key.age;
  };
}
