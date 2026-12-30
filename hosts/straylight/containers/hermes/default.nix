{ config, lib, ... }:
let
  state = "/data/hermes";
  varLib = "${state}/var/lib/hermes";
  hermesHome = "${varLib}/.hermes";
  profileHomes = [
    hermesHome
    "${hermesHome}/profiles/*"
  ];
in
{
  containers.hermes = {
    network.hostnames."hermes.teiss.org" = 9120;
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
      sqlite = lib.concatMap (home: [
        "${home}/*.db"
        "${home}/*/*.db"
      ]) profileHomes;
      exclude = lib.concatMap (home: [
        "${home}/.env"
        "${home}/auth.json"
        "${home}/cache"
        "${home}/logs"
        "${home}/mcp-tokens"
        "${home}/webapp/session-token"
      ]) profileHomes;
    };
    config.services.hermes-agent.settings.dashboard.trusted_proxies = [
      config.containers.hermes.hostAddress
    ];
  };
}
