{ inputs, ... }:
{
  imports = [ inputs.self.homeModules.profiles.coding ];
  services.t3-remote-control = {
    enable = true;
    # Straylight's Caddy reaches it over the private link; the container firewall admits only the host.
    listenAddress = "0.0.0.0";
  };
  home.stateVersion = "26.05";
}
