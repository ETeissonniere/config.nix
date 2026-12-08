{ lib, ... }:
let
  # A dynamic user would move the state beneath /var/lib/private, which the
  # container's persistent bind mount cannot follow.
  staticUser = name: {
    users.users.${name} = {
      isSystemUser = true;
      group = "media";
    };
    systemd.services.${name}.serviceConfig = {
      DynamicUser = lib.mkForce false;
      User = name;
      Group = "media";
    };
  };
  signInAtProxy.auth.method = "External";
in
{
  imports = [
    ../media-group.nix
    ./recyclarr.nix
    ./vpn.nix
    (staticUser "prowlarr")
    (staticUser "shelfmark")
  ];

  persistence.directories = [
    "/var/lib/bazarr"
    "/var/lib/prowlarr"
    "/var/lib/qBittorrent"
    "/var/lib/radarr"
    "/var/lib/recyclarr"
    "/var/lib/shelfmark"
    "/var/lib/sonarr"
  ];

  services.sonarr = {
    enable = true;
    group = "media";
    settings = signInAtProxy;
  };
  services.radarr = {
    enable = true;
    group = "media";
    settings = signInAtProxy;
  };
  services.prowlarr = {
    enable = true;
    settings = signInAtProxy;
  };
  services.bazarr = {
    enable = true;
    group = "media";
  };
  services.flaresolverr.enable = true;

  services.qbittorrent = {
    enable = true;
    group = "media";
    serverConfig = {
      LegalNotice.Accepted = true;
      BitTorrent.Session = {
        # Torrent traffic only ever leaves through the VPN; see vpn.nix.
        Interface = "wg0";
        InterfaceName = "wg0";
        DefaultSavePath = "/media/downloads";
        # Remove torrents once downloaded, without seeding.
        GlobalMaxRatio = 0;
        ShareLimitAction = "Remove";
      };
      Preferences.WebUI = {
        # The other apps in this guest connect over loopback.
        LocalHostAuth = false;
        AuthSubnetWhitelistEnabled = true;
      };
    };
  };

  services.shelfmark = {
    enable = true;
    environment = {
      FLASK_HOST = "0.0.0.0";
      ONBOARDING = "false";
      DISABLE_LOCAL_AUTH = "true";
      CALIBRE_WEB_URL = "https://books.teiss.org";
      BOOKS_OUTPUT_MODE = "folder";
      INGEST_DIR = "/books";
      FILE_ORGANIZATION = "organize";
      TEMPLATE_ORGANIZE = "{Author}/{Title} ({Year})";
      SEARCH_MODE = "universal";
      METADATA_PROVIDER = "openlibrary";
      OPENLIBRARY_ENABLED = "true";
      DIRECT_DOWNLOAD_ENABLED = "true";
      AA_BASE_URL = "auto";
      PROWLARR_ENABLED = "true";
      PROWLARR_URL = "http://127.0.0.1:9696";
      PROWLARR_TORRENT_CLIENT = "qbittorrent";
      QBITTORRENT_URL = "http://127.0.0.1:8080";
      QBITTORRENT_CATEGORY = "books";
      QBITTORRENT_DOWNLOAD_DIR = "/media/downloads/books";
    };
  };
  systemd.services = lib.mkMerge [
    # New files stay writable by every app in the media group.
    (lib.genAttrs
      [
        "bazarr"
        "qbittorrent"
        "radarr"
        "shelfmark"
        "sonarr"
      ]
      (_: {
        serviceConfig.UMask = lib.mkForce "0002";
      })
    )
    # PROWLARR_API_KEY and AA_MIRROR_URLS.
    { shelfmark.serviceConfig.EnvironmentFile = "/run/secrets/shelfmark.env"; }
  ];
}
