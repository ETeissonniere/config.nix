{ config, inputs, ... }:
{
  systemd.services."container@pocket-id".serviceConfig = {
    MemoryMax = "384M";
    TasksMax = 128;
  };

  containers.pocket-id = {
    network.hostnames."auth.teiss.org" =
      config.containers.pocket-id.config.services.pocket-id.settings.PORT;
    persistence = {
      directory = "/persist/pocket-id";
      directories = [
        "/var/lib/pocket-id"
      ];
    };
    backup = {
      paths = [ "/var/lib/pocket-id" ];
      sqlite = [ "/var/lib/pocket-id/pocket-id.db" ];
    };
    secrets.encryption-key = inputs.self.lib.secrets.chiba.pocket-id-encryption-key;
  };
}
