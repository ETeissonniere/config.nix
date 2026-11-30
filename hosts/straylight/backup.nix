{ config, lib, ... }:
{
  services.nas-backups = lib.mkIf config.services.agent-backups.enable {
    nasShare = "//nas.teiss.org/personal_folder";
    nasCredentials = config.age.secrets.nas-backup-creds.path;
  };

  services.agent-backups = {
    # Enable after running `just secrets-rekey` on a Mac to generate straylight's rekeyed secrets.
    enable = false;
    hostLabel = "slopcannon";
    homeDir = "/data/slopcannon/home/${config.me.username}";
    encryptionKeyFile = lib.mkIf config.services.agent-backups.enable config.age.secrets.restic-password.path;
  };
}
