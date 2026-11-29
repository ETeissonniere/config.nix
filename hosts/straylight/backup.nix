{ config, lib, ... }:
{
  services.nas-backups = lib.mkIf config.services.agent-backups.enable {
    nasShare = "//nas.teiss.org/personal_folder";
    nasCredentials = config.age.secrets.nas-backup-creds.path;
  };

  services.agent-backups = {
    # Enable after creating secrets/straylight/{nas-backup-creds,restic-password}.age and rekeying.
    enable = false;
    hostLabel = "slopcannon";
    homeDir = "/data/slopcannon/home/${config.me.username}";
    encryptionKeyFile = lib.mkIf config.services.agent-backups.enable config.age.secrets.restic-password.path;
  };
}
