{
  # DoT needs a correct clock, and the tmpfs root forgets it on reboot, so NTP
  # must not need DNS. NTS still verifies the server by this name.
  networking = {
    timeServers = [ "time.cloudflare.com" ];
    hosts."162.159.200.1" = [ "time.cloudflare.com" ];
  };
  services.chrony = {
    enable = true;
    enableNTS = true;
    # The clock may be far off at boot, so let the first update skip the
    # certificate validity dates that NTS would otherwise reject.
    extraConfig = "nocerttimecheck 1";
  };
}
