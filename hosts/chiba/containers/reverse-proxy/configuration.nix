{ inputs, ... }:
{
  imports = [ inputs.self.nixosModules.profiles.reverse-proxy ];
  services.avahi.settings.server.allow-interfaces = [ "eth0" ];
  services.caddy.environmentFile = "/run/secrets/caddy.env";
}
