{
  systemd.services."container@tailscale".reloadIfChanged = true;

  containers.tailscale = {
    network.role = "lan";
    limits = {
      MemoryMax = "256M";
      TasksMax = 128;
    };
    enableTun = true;
    persistence = {
      directory = "/persist/tailscale";
      directories = [ "/var/lib/tailscale" ];
    };
  };
}
