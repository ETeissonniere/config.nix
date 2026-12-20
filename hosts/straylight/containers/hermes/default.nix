{ config, ... }:
let
  state = "/data/hermes";
  varLib = "${state}/var/lib/hermes";
  hermesHome = "${varLib}/.hermes";
in
{
  containers.hermes = {
    network.hostnames."hermes.teiss.org" =
      config.containers.hermes.config.services.hermes-agent.backend.port;
    stateDirectory = state;
    volumes = {
      "/var/lib/hermes" = varLib;
    };
    backup = {
      paths = [
        "${state}/var/lib/nixos"
        hermesHome
        "${varLib}/workspace"
      ];
      sqlite = [
        "${hermesHome}/*.db"
        "${hermesHome}/*/*.db"
      ];
      exclude = [
        "${hermesHome}/.env"
        "${hermesHome}/auth.json"
        "${hermesHome}/cache"
        "${hermesHome}/logs"
      ];
    };
    config.services.hermes-agent.settings.dashboard.trusted_proxies = [
      config.containers.hermes.hostAddress
    ];
  };
}
