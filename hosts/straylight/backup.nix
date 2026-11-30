{ config, ... }:
{
  services.nas-backups = {
    # personal_folder of the backup user, not my actual user
    nasShare = "//nas.teiss.org/personal_folder";
    nasCredentials = config.age.secrets.nas-backup-creds.path;
    encryptionKeyFile = config.age.secrets.restic-password.path;
  };
}
