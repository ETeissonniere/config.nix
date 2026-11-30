{
  # Switch the running container in place, so only tailscaled restarts briefly
  # instead of the whole container dropping remote deploys.
  systemd.services."container@tailscale".reloadIfChanged = true;

  containers.tailscale = {
    limits = {
      MemoryMax = "256M";
      TasksMax = 128;
    };
    enableTun = true;
    persistence = {
      directory = "/persist/tailscale";
      directories = [ "/var/lib/tailscale" ];
    };
    config = {
      services.tailscale = {
        enable = true;
        openFirewall = true;
        useRoutingFeatures = "server";
        extraSetFlags = [
          "--advertise-routes=192.168.86.0/24"
          "--accept-dns=true"
        ];
      };
    };
  };
}
