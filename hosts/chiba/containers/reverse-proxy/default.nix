{ config, ... }:
let
  pocketId = config.containers.pocket-id.config.services.pocket-id.settings;
in
{
  containers.reverse-proxy = {
    limits = {
      MemoryMax = "256M";
      TasksMax = 128;
    };
    persistence = {
      directory = "/persist/reverse-proxy";
      directories = [ "/var/lib/caddy" ];
    };
    secrets = [ config.age.secrets.caddy-environment ];
    config = { inputs, ... }: {
      imports = [ inputs.self.nixosModules.profiles.reverse-proxy ];
      services.avahi.settings.server.allow-interfaces = [ "eth0" ];
      services.caddy = {
        environmentFile = "/run/secrets/caddy.env";
        virtualHosts."auth.teiss.org".extraConfig = ''
          reverse_proxy ${pocketId.HOST}:${toString pocketId.PORT}
        '';
      };
    };
  };
}
