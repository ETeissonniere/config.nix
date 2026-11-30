{ config, ... }:
let
  storage = config.containers.slopkiddy.persistence.directory;
in
{
  containers.slopkiddy = {
    nvidia.enable = true;
    persistence = {
      directory = "/data/slopkiddy";
      directories = [
        "/var/lib/slopkiddy"
        "/var/lib/caddy"
        "/var/lib/open-webui"
      ];
    };
    backup = {
      enable = true;
      # Stop briefly at night so Open WebUI's SQLite database (webui.db) is copied cleanly.
      stopWhileCopying = true;
      exclude = [
        # Reproducible ACME certificates and llama-swap runtime state.
        "/var/lib/caddy"
        "/var/lib/slopkiddy"
        # Downloaded embedding models and runtime caches recreated on startup.
        "/var/lib/open-webui/.cache"
        "/var/lib/open-webui/data/cache"
        "/var/lib/open-webui/hf_home"
        "/var/lib/open-webui/transformers_home"
      ];
    };
    secrets = [
      config.age.secrets.webui-environment
      config.age.secrets.slopkiddy-caddy-environment
    ];
    # Manually populated SSD storage; model weights never enter the Nix store.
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
    };
  };

  systemd.tmpfiles.rules = [
    # Reach models without granting directory listing access to container state.
    "a+ ${storage} - - - - u:${config.me.username}:--x"
    "A+ ${storage}/models - - - - u:${config.me.username}:rwX,d:u:${config.me.username}:rwx"
    "d ${storage}/models 0755 root root -"
    "d ${storage}/models/text 0755 root root -"
    "d ${storage}/models/images 0755 root root -"
    "d ${storage}/models/images/diffusion_models 0755 root root -"
    "d ${storage}/models/images/text_encoders 0755 root root -"
    "d ${storage}/models/images/vae 0755 root root -"
  ];
}
