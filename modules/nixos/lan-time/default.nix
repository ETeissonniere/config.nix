let
  dns = import ../../../lib/dns.nix;
in
{
  # Pinned so time never waits on DNS, whose DNS-over-TLS needs a correct clock.
  networking = {
    hosts = {
      ${dns.address} = [ dns.dotName ];
      "162.159.200.1" = [ "time.cloudflare.com" ];
    };
    # Keeps the time verified while chiba is down.
    timeServers = [ "time.cloudflare.com" ];
  };
  services.chrony = {
    enable = true;
    enableNTS = true;
    extraConfig = "server ${dns.dotName} iburst nts prefer";
  };
}
