{ config, ... }:
{
  containers.fogline = {
    # The e-ink display fetches images from URLs built from Fogline's own address, so it needs LAN.
    network.role = "lan";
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
