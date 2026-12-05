{
  containers.tailscale = {
    # Remote deploys reach Chiba through this container, so a restart mid-switch cuts their SSH session.
    restartIfChanged = false;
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
