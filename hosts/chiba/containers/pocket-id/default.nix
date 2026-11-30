{ config, ... }:
let
  port = 1411;
in
{
  containers.pocket-id = {
    limits = {
      MemoryMax = "384M";
      TasksMax = 128;
    };
    persistence = {
      directory = "/persist/pocket-id";
      directories = [
        "/var/lib/pocket-id"
      ];
    };
    backup = {
      enable = true;
      # Stop briefly at night so SQLite (pocket-id.db) is copied cleanly.
      stopWhileCopying = true;
      exclude = [ "/var/lib/nixos" ];
    };
    secrets = [ config.age.secrets.pocket-id-encryption-key ];
    config = { pkgs, ... }: {
      networking.firewall.interfaces.pocket-backend.allowedTCPPorts = [ port ];
      services.avahi.settings.server.allow-interfaces = [ "eth0" ];

      services.pocket-id = {
        enable = true;
        credentials.ENCRYPTION_KEY = "/run/secrets/encryption-key";
        settings = {
          APP_URL = "https://auth.teiss.org";
          PORT = port;
          ACTORS_HOST = "127.0.0.1";
          TRUST_PROXY = true;
          DB_CONNECTION_STRING = "/var/lib/pocket-id/pocket-id.db";
          UI_CONFIG_DISABLED = true;
          APP_NAME = "B&E Auth";
          HOME_PAGE_URL = "/settings/apps";
          ALLOW_USER_SIGNUPS = "disabled";
          EMAIL_VERIFICATION = "disabled";
          WEBAUTHN_USER_VERIFICATION = "required";
          WEBAUTHN_ALLOW_SYNCED_PASSKEYS = true;
          AUTO_CREATE_OIDC_CLIENT_SECRET = true;
          ANALYTICS_DISABLED = true;
          VERSION_CHECK_DISABLED = true;
        };
      };
      environment.systemPackages = [ pkgs.pocket-id ];
    };
  };
}
