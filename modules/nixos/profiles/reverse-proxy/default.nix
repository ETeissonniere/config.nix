{ inputs, pkgs, ... }:
{
  services.caddy = {
    enable = true;
    package = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.caddy-cloudflare;
    globalConfig = ''
      email {$ACME_EMAIL}
      cert_issuer acme {
        dns cloudflare {env.CF_API_TOKEN}
        # Internal DNS shadows teiss.org; ACME must query public DNS.
        resolvers 1.1.1.1 1.0.0.1
      }
    '';
  };
  # Keep certificates and the ACME account across reboots of the hosts' ephemeral roots.
  preservation.preserveAt."/persist".directories = [
    {
      directory = "/var/lib/caddy";
      user = "caddy";
      group = "caddy";
      mode = "0700";
    }
  ];
}
