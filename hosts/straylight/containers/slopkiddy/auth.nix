{ config, inputs, ... }:
{
  imports = [ inputs.self.nixosModules.profiles.reverse-proxy ];

  services.caddy = {
    environmentFile = "/run/secrets/slopkiddy-caddy-environment";
    virtualHosts."openwebui.teiss.org".extraConfig = ''
      reverse_proxy 127.0.0.1:${toString config.services.open-webui.port}
    '';
    virtualHosts."comfy.teiss.org".extraConfig = ''
      reverse_proxy ${config.services.oauth2-proxy.httpAddress}
    '';
  };

  services.oauth2-proxy = {
    enable = true;
    provider = "oidc";
    oidcIssuerUrl = "https://auth.teiss.org";
    keyFile = "/run/secrets/comfyui-oauth-environment";
    httpAddress = "127.0.0.1:4180";
    redirectURL = "https://comfy.teiss.org/oauth2/callback";
    upstream = "http://127.0.0.1:${toString (builtins.head config.services.nginx.virtualHosts.comfyui.listen).port}/";
    scope = "openid profile email groups";
    email.domains = [ "*" ];
    reverseProxy = true;
    trustedProxyIP = [ "127.0.0.1" ];
    passBasicAuth = false;
    cookie = {
      name = "__Host-comfyui";
      secure = true;
      httpOnly = true;
      refresh = "5m";
      expire = "8h";
    };
    extraConfig = {
      insecure-oidc-allow-unverified-email = true;
      code-challenge-method = "S256";
      skip-provider-button = true;
      proxy-websockets = true;
      upstream-timeout = "3600s";
      cookie-samesite = "lax";
    };
  };
}
