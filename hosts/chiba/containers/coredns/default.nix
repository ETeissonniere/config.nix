{ inputs, ... }:
{
  systemd.services."container@coredns".serviceConfig = {
    MemoryMax = "256M";
    TasksMax = 128;
  };

  containers.coredns = {
    network.role = "lan";
    # Keeps Caddy's ACME account and certificate so restarts don't reissue.
    persistence = {
      directory = "/persist/coredns";
      directories = [ "/var/lib/caddy" ];
    };
    secrets."caddy.env" = inputs.self.lib.secrets.chiba.caddy-environment;
  };
}
