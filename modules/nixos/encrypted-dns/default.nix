{
  # Send this machine's own lookups to chiba over DNS-over-TLS. Strict mode fails
  # closed instead of falling back to plaintext.
  networking.nameservers = [ "192.168.86.51#dns.teiss.org" ];
  # The router's DHCP-provided resolver only speaks plain DNS.
  networking.dhcpcd.extraConfig = "nohook resolv.conf";
  services.resolved = {
    enable = true;
    settings.Resolve.DNSOverTLS = true;
  };
}
