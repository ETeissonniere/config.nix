{ config, inputs, ... }:
{
  imports = [ inputs.self.nixosModules.profiles.reverse-proxy ];

  services.caddy = {
    environmentFile = "/run/secrets/slopkiddy-caddy-environment";
    virtualHosts."openwebui.teiss.org".extraConfig = ''
      reverse_proxy 127.0.0.1:${toString config.services.open-webui.port}
    '';
  };
}
