{
  services.tailscale = {
    enable = true;
    openFirewall = true;
    useRoutingFeatures = "server";
    extraDaemonFlags = [ "--no-logs-no-support" ];
    extraSetFlags = [
      "--advertise-routes=192.168.86.0/24"
      "--accept-dns=true"
    ];
  };
}
