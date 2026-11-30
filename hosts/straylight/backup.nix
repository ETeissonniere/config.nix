{ config, ... }:
{
  services.nas-backups = {
    nasShare = "//nas.teiss.org/personal_folder";
    nasCredentials = config.age.secrets.nas-backup-creds.path;
  };

  services.agent-backups = {
    enable = true;
    hostLabel = "slopcannon";
    homeDir = "/data/slopcannon/home/${config.me.username}";
    encryptionKeyFile = config.age.secrets.restic-password.path;
  };
}
