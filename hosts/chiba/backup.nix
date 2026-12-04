{ config, ... }:
{
  services.nas-backups = {
    nasShare = "//gollum.local/personal_folder";
    nasCredentials = config.age.secrets.nas-backup-creds.path;
    encryptionKeyFile = config.age.secrets.restic-password.path;
  };
}
