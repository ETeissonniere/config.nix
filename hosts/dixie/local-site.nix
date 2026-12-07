# A Caddy site for a service on the host itself, with the TLS policy guests' sites get.
port:
let
  inherit (import ../../lib/crypto.nix) tls;
in
{
  extraConfig = ''
    tls {
      protocols ${tls.caddyProtocols}
    }

    reverse_proxy 127.0.0.1:${toString port}'';
}
