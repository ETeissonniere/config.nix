{ config, ... }:
{
  containers.pocket-id = {
    limits = {
      MemoryMax = "384M";
      TasksMax = 128;
    };
    persistence = {
      directory = "/persist/pocket-id";
      directories = [
        "/var/lib/pocket-id"
      ];
    };
    backup = {
      enable = true;
      stopWhileCopying = true;
      exclude = [ "/var/lib/nixos" ];
    };
    secrets = [ config.age.secrets.pocket-id-encryption-key ];
  };
}
