{ lib, ... }:
let
  renamed = {
    nas = "files";
    immich = "photos";
    jellyfin = "watch";
    grimmory = "books";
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
      extraConfig = "redir https://${new}.teiss.org{uri} permanent";
    }
  ) renamed;
}
