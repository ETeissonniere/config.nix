{ config, ... }:
{
  containers.fogline = {
    limits = {
      MemoryMax = "256M";
      TasksMax = 128;
    };
    persistence = {
      directory = "/persist/fogline";
      directories = [ "/var/lib/fogline" ];
    };
    secrets = [ config.age.secrets.fogline-environment ];
    config = { inputs, ... }: {
      imports = [
        inputs.self.nixosModules.encrypted-dns
        inputs.fogline.nixosModules.default
      ];
      services.fogline = {
        enable = true;
        openFirewall = true;
        environmentFile = "/run/secrets/calendar.env";
      };
    };
  };
}
