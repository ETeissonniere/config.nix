{ config, ... }:
{
  containers.coredns = {
    limits = {
      MemoryMax = "256M";
      TasksMax = 128;
    };
    # Keeps Caddy's ACME account and certificate so restarts don't reissue.
    persistence = {
      directory = "/persist/coredns";
      directories = [ "/var/lib/caddy" ];
    };
    secrets = [ config.age.secrets.caddy-environment ];
  };
}
