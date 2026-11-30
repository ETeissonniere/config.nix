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
    secrets = [ config.age.secrets.pocket-id-encryption-key ];
  };
}
