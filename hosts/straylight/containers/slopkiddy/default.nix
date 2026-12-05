{ config, inputs, ... }:
let
  models = "/data/models";
  owner = "${config.me.username} users";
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
    secrets.webui-environment = inputs.self.lib.secrets.straylight.webui-environment;
    # Manually populated SSD storage; model weights never enter the Nix store.
    bindMounts."/models" = {
      hostPath = models;
      isReadOnly = true;
    };
  };

  systemd.tmpfiles.rules = map (dir: "d ${models}${dir} 0755 ${owner} -") [
    ""
    "/text"
    "/images"
    "/images/diffusion_models"
    "/images/text_encoders"
    "/images/vae"
  ];
}
