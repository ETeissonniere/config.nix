let
  dns = import ../../../lib/dns.nix;
in
{
  networking.nameservers = [ "${dns.address}#${dns.dotName}" ];
  # The router's DHCP-provided resolver only speaks plain DNS.
  networking.dhcpcd.extraConfig = "nohook resolv.conf";
  services.resolved = {
    enable = true;
    settings.Resolve.DNSOverTLS = true;
  };
}
