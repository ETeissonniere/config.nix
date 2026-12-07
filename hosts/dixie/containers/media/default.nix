{
  config,
  inputs,
  lib,
  ...
}:
let
  secrets = import ../../secrets.nix { inherit inputs lib; };
  apps = {
    tv = {
      port = 8989;
      group = "B&E";
    };
    movies = {
      port = 7878;
      group = "B&E";
    };
    indexers = {
      port = 9696;
      group = "B&E";
    };
    subtitles = {
      port = 6767;
      group = "B&E";
    };
    book-requests = {
      port = 8084;
      group = "B&E";
    };
    downloads = {
      port = 8080;
      group = "homelab-admins";
    };
  };
  hostname = name: "${name}.teiss.org";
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

  sso.protected = lib.mapAttrs' (name: app: lib.nameValuePair (hostname name) app.group) apps;

  containers.media = {
    network.hostnames = lib.mapAttrs' (name: app: lib.nameValuePair (hostname name) app.port) apps;
    persistence.directory = "/fast/media";
    dataMounts = {
      "/media".hostPath = "/tank/media";
      "/bookdrop".hostPath = "/tank/bookdrop";
    };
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
