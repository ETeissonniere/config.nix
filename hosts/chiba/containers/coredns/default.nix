{ inputs, ... }:
{
  containers.coredns = {
    network.role = "lan";
    limits = {
      MemoryMax = "256M";
      TasksMax = 128;
    };
    persistence.directory = "/persist/coredns";
    secrets."caddy.env" = inputs.self.lib.secrets.chiba.caddy-environment;
  };
}
