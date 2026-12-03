{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  inherit (import ../../../../lib/crypto.nix) tls;
in
{
  imports = [ inputs.self.nixosModules.encrypted-dns ];

  options.services.caddy.virtualHosts = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        extraConfig = ''
          tls {
            protocols ${tls.caddyProtocols}
          }
        '';
      }
    );
  };

  config = {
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
    preservation.preserveAt."/persist".directories = [
      {
        directory = "/var/lib/caddy";
        user = "caddy";
        group = "caddy";
        mode = "0700";
      }
    ];
  };
}
