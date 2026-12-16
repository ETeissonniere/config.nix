{ config, ... }:
{
  containers.hermes = {
    network.hostnames."hermes.teiss.org" =
      config.containers.hermes.config.services.hermes-agent.backend.port;
    stateDirectory = "/data/hermes";
    volumes = {
      "/var/lib/hermes" = "/data/hermes/var/lib/hermes";
    };
    config.services.hermes-agent.settings.dashboard.trusted_proxies = [
      config.containers.hermes.hostAddress
    ];
  };
}
