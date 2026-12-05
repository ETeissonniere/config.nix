{ inputs, ... }:
{
  containers.fogline = {
    network.role = "lan";
    limits = {
      MemoryMax = "256M";
      TasksMax = 128;
    };
    persistence = {
      directory = "/persist/fogline";
      directories = [ "/var/lib/fogline" ];
    };
    secrets."calendar.env" = inputs.self.lib.secrets.chiba.fogline-environment;
  };
}
