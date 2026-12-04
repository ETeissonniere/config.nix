{ config, ... }:
{
  containers.pocket-id = {
    network.hostnames."auth.teiss.org" =
      config.containers.pocket-id.config.services.pocket-id.settings.PORT;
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
