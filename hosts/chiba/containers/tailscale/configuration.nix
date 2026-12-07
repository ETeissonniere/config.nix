{
  persistence.directories = [ "/var/lib/tailscale" ];
  services.tailscale = {
    enable = true;
    openFirewall = true;
    useRoutingFeatures = "server";
    extraSetFlags = [
      "--advertise-routes=192.168.86.0/24"
      "--accept-dns=true"
    ];
  };
}
