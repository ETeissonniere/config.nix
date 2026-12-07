# One oauth2-proxy in front of every app that has no sign-in of its own.
# Caddy asks it whether a request is signed in through Pocket ID and in the
# group the hostname requires.
{ config, lib, ... }:
let
  cfg = config.sso;
  proxy = config.services.oauth2-proxy.httpAddress;
in
{
  options.sso.protected = lib.mkOption {
    type = lib.types.attrsOf lib.types.nonEmptyStr;
    default = { };
    example = {
      "tv.teiss.org" = "B&E";
    };
    description = "Hostnames served by Caddy, each mapped to the Pocket ID group allowed in.";
  };

  config = lib.mkIf (cfg.protected != { }) {
    services.oauth2-proxy = {
      enable = true;
      provider = "oidc";
      oidcIssuerUrl = "https://auth.teiss.org";
      # OAUTH2_PROXY_CLIENT_ID, OAUTH2_PROXY_CLIENT_SECRET and OAUTH2_PROXY_COOKIE_SECRET.
      keyFile = "${config.age.secretsDir}/sso-environment";
      httpAddress = "127.0.0.1:4180";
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
        # Access follows the group and stable identity, not email ownership.
        insecure-oidc-allow-unverified-email = true;
      };
    };

    services.caddy.virtualHosts = lib.mapAttrs (_: group: {
      extraConfig = lib.mkBefore ''
        @app not path /oauth2/*
        forward_auth @app ${proxy} {
          uri /oauth2/auth?allowed_groups=${lib.escapeURL group}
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
    }) cfg.protected;
  };
}
