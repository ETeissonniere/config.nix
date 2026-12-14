let
  dns = import ../../../lib/dns.nix;
in
{
  # Cloudflare keeps the time verified while chiba is down.
  imports = [ ../nts-time ];

  networking.hosts.${dns.address} = [ dns.dotName ];
  services.chrony.extraConfig = "server ${dns.dotName} iburst nts prefer";
}
