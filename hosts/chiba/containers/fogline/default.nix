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
    extraFlags = [
      "--bind-ro=${builtins.dirOf config.age.secrets.fogline-environment.path}:/run/secrets:idmap"
    ];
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
  systemd.services."container@fogline".restartTriggers = [
    config.age.secrets.fogline-environment.file
  ];
}
