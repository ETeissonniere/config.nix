{ config, lib, ... }:
let
  proxy = config.services.oauth2-proxy.httpAddress;
  group = {
    "files.teiss.org" = "B&E";
    "tv.teiss.org" = "B&E";
    "movies.teiss.org" = "B&E";
    "indexers.teiss.org" = "B&E";
    "subtitles.teiss.org" = "B&E";
    "book-requests.teiss.org" = "B&E";
    "downloads.teiss.org" = "homelab-admins";
    "disks.teiss.org" = "homelab-admins";
    "status.teiss.org" = "homelab-admins";
  };
in
{
  services.oauth2-proxy = {
    enable = true;
    provider = "oidc";
    oidcIssuerUrl = "https://auth.teiss.org";
    keyFile = "${config.age.secretsDir}/sso-environment";
    # The callback URL follows the hostname Caddy forwards, so one client serves every app.
    reverseProxy = true;
    trustedProxyIP = [ "127.0.0.1" ];
    setXauthrequest = true;
    scope = "openid email profile groups";
    email.domains = [ "*" ];
    cookie.expire = "1h0m0s";
    cookie.refresh = "0h30m0s";
    extraConfig = {
      skip-provider-button = true;
      code-challenge-method = "S256";
      cookie-csrf-per-request = true;
      user-id-claim = "sub";
      insecure-oidc-allow-unverified-email = true;
    };
  };

  services.caddy.virtualHosts = lib.mapAttrs (_: allowed: {
    extraConfig = lib.mkBefore ''
      @app not path /oauth2/*
      forward_auth @app ${proxy} {
        uri /oauth2/auth?allowed_groups=${lib.escapeURL allowed}
        copy_headers X-Auth-Request-Preferred-Username X-Auth-Request-Email
        @signedOut status 401
        handle_response @signedOut {
          redir * /oauth2/start?rd={uri}
        }
      }
      handle /oauth2/* {
        reverse_proxy ${proxy}
      }
    '';
  }) group;
}
