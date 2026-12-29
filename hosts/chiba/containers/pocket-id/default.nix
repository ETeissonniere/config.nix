{ config, inputs, ... }:
let
  data = "/persist/pocket-id/var/lib/pocket-id";
in
{
  systemd.services."container@pocket-id".serviceConfig = {
    MemoryMax = "384M";
    TasksMax = 128;
  };

  containers.pocket-id = {
    network.hostnames."auth.teiss.org" =
      config.containers.pocket-id.config.services.pocket-id.settings.PORT;
    stateDirectory = "/persist/pocket-id";
    volumes."/var/lib/pocket-id" = data;
    backup = {
      paths = [ data ];
      sqlite = [
        "${data}/pocket-id.db"
        "${data}/francis.db"
      ];
    };
    secrets.encryption-key = inputs.self.lib.secrets.chiba.pocket-id-encryption-key;
  };
}
