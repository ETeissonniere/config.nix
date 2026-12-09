{
  systemd.services."container@tailscale" = {
    reloadIfChanged = true;
    serviceConfig = {
      MemoryMax = "256M";
      TasksMax = 128;
    };
  };

  containers.tailscale = {
    network.role = "lan";
    enableTun = true;
    persistence = {
      directory = "/persist/tailscale";
      directories = [ "/var/lib/tailscale" ];
    };
  };
}
