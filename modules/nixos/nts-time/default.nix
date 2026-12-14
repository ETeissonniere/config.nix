{
  # Pinned so time never waits on DNS, whose DNS-over-TLS needs a correct clock.
  networking = {
    timeServers = [ "time.cloudflare.com" ];
    hosts."162.159.200.1" = [ "time.cloudflare.com" ];
  };
  services.chrony = {
    enable = true;
    enableNTS = true;
  };
}
