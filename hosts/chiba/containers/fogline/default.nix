{ config, ... }:
{
  containers.fogline = {
    # The e-ink display fetches images from URLs Fogline builds from its own
    # address, so it needs a LAN address the display can reach.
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
