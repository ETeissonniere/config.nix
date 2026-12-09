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
    stateDirectory = "/persist/tailscale";
    volumes."/var/lib/tailscale" = "/persist/tailscale/var/lib/tailscale";
  };
}
