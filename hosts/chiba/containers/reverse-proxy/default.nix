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
    # Wired here because the address comes from another guest's system.
    config.services.caddy.virtualHosts."auth.teiss.org".extraConfig = ''
      reverse_proxy ${pocketId.HOST}:${toString pocketId.PORT}
    '';
  };
}
