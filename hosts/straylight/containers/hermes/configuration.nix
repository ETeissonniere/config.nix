{
  config,
  inputs,
  pkgs,
  ...
}:
let
  sessionTokenFile = "${config.services.hermes-agent.stateDir}/session-token";
in
{
  imports = [ inputs.hermes-agent.nixosModules.default ];

  services.hermes-agent = {
    enable = true;
    addToSystemPackages = true;
    backend = {
      mode = "dashboard";
      host = "0.0.0.0";
      port = 9119;
      inherit sessionTokenFile;
    };
    settings.dashboard.public_url = "https://hermes.teiss.org";
  };

  systemd.services.hermes-backend.preStart = ''
    if [ ! -s ${sessionTokenFile} ]; then
      (umask 077 && ${pkgs.openssl}/bin/openssl rand -hex 32 > ${sessionTokenFile})
    fi
  '';
}
