{ config, ... }:
let
  storage = config.containers.slopkiddy.persistence.directory;
in
{
  containers.slopkiddy = {
    network.hostnames."openwebui.teiss.org" =
      config.containers.slopkiddy.config.services.open-webui.port;
    nvidia.enable = true;
    persistence = {
      directory = "/data/slopkiddy";
      directories = [
        "/var/lib/slopkiddy"
        "/var/lib/open-webui"
      ];
    };
    secrets = [ config.age.secrets.webui-environment ];
    # Manually populated SSD storage; model weights never enter the Nix store.
    bindMounts."/models" = {
      hostPath = "${storage}/models";
      isReadOnly = true;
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
