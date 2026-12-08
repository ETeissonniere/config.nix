# The addresses the Ugreen NAS served, each sent to the role that replaced it.
# Chiba answers every Caddy site here with Dixie's address, so these also move
# the names over. `nas.teiss.org` stays the SMB and Time Machine server.
{ lib, ... }:
let
  inherit (import ../../lib/crypto.nix) tls;
  renamed = {
    nas = "files";
    immich = "photos";
    jellyfin = "watch";
    grimmory = "books";
    booklore = "books";
    shelfmark = "book-requests";
    gitea = "git";
    sonarr = "tv";
    radarr = "movies";
    prowlarr = "indexers";
    bazarr = "subtitles";
    qbit = "downloads";
  };
in
{
  services.caddy.virtualHosts = lib.mapAttrs' (
    old: new:
    lib.nameValuePair "${old}.teiss.org" {
      extraConfig = ''
        tls {
          protocols ${tls.caddyProtocols}
        }

        redir https://${new}.teiss.org{uri} permanent'';
    }
  ) renamed;
}
