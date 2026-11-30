{ inputs, ... }:
{
  imports = [ inputs.fogline.nixosModules.default ];
  services.fogline = {
    enable = true;
    openFirewall = true;
    environmentFile = "/run/secrets/calendar.env";
  };
}
