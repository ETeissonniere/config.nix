{ config, ... }:
{
  containers.fogline = {
    limits = {
      MemoryMax = "256M";
      TasksMax = 128;
    };
    persistence = {
      directory = "/persist/fogline";
      directories = [ "/var/lib/fogline" ];
    };
    secrets = [ config.age.secrets.fogline-environment ];
  };
}
