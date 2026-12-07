{
  config,
  inputs,
  lib,
  ...
}:
let
  secrets = import ../../secrets.nix { inherit inputs lib; };
  ports = lib.mapAttrs' (name: lib.nameValuePair "${name}.teiss.org") {
    tv = 8989;
    movies = 7878;
    indexers = 9696;
    subtitles = 6767;
    book-requests = 8084;
    downloads = 8080;
  };
in
{
  storage.datasets = {
    "fast/media".snapshots = "hourly";
    # Downloads and libraries share one dataset, so an import is a hardlink rather than a copy.
    # No snapshots: they would keep every deleted download for months.
    "tank/media" = { };
  };
  systemd.tmpfiles.rules = [ "d /tank/media 2775 root 2100 -" ];
  boot.kernelModules = [ "wireguard" ];

  sso.protected = lib.mapAttrs (_: _: "B&E") ports // {
    "downloads.teiss.org" = "homelab-admins";
  };

  containers.media = {
    network.hostnames = ports;
    stateDirectory = "/fast/media";
    volumes = {
      "/media" = "/tank/media";
      "/books" = "/tank/books";
    }
    // lib.genAttrs [
      "/var/lib/bazarr"
      "/var/lib/prowlarr"
      "/var/lib/qBittorrent"
      "/var/lib/radarr"
      "/var/lib/recyclarr"
      "/var/lib/shelfmark"
      "/var/lib/sonarr"
    ] (_: { });
    secrets = secrets.forContainer {
      vpn-private-key = "vpn-private-key";
      sonarr-api-key = "sonarr-api-key";
      radarr-api-key = "radarr-api-key";
      "shelfmark.env" = "shelfmark-environment";
    };
    # Sign-in happens at the host's Caddy, the only client that reaches the Web UI.
    config.services.qbittorrent.serverConfig.Preferences.WebUI.AuthSubnetWhitelist =
      "${config.containers.media.hostAddress}/32";
  };
}
