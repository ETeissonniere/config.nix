{ config, ... }:
let
  storage = config.containers.slopkiddy.persistence.directory;
in
{
  imports = [ ./model-sync.nix ];

  containers.slopkiddy = {
    ephemeral = true;
    nvidia.enable = true;
    persistence = {
      directory = "/data/slopkiddy";
      directories = [
        "/var/lib/slopkiddy"
        "/var/lib/caddy"
        "/var/lib/open-webui"
      ];
    };
    # Match the container's private UID mapping, including root-owned secret files.
    extraFlags = [
      "--bind-ro=${builtins.dirOf config.age.secrets.webui-environment.path}:/run/secrets:idmap"
    ];
    bindMounts."/models" = {
      hostPath = "${storage}/models";
      isReadOnly = true;
    };
    config = {
      imports = [
        ./services/open-webui
        ./services/stable-diffusion-cpp
        ./services/llama-cpp
        ./services/llama-swap
        ./auth.nix
        ./inference.nix
        ./webui.nix
      ];
      nixpkgs.config.allowUnfree = true;
      networking.hostName = "slopkiddy";
      system.stateVersion = "26.05";
    };
  };

  systemd.services."container@slopkiddy".restartTriggers =
    map (name: config.age.secrets.${name}.file)
      [
        "webui-environment"
        "slopkiddy-caddy-environment"
      ];

  systemd.tmpfiles.rules = [
    # Explicit mask keeps these ACLs effective after tmpfiles reapplies 0700.
    "a+ ${storage} - - - - u:${config.me.username}:--x,u:model-sync:--x,m::--x"
  ];
}
