{ config, ... }:
let
  models = "/data/models";
  owner = "${config.me.username} users";
in
{
  containers.slopkiddy = {
    network.hostnames."slopkiddy.teiss.org" =
      config.containers.slopkiddy.config.services.llama-swap.port;
    nvidia.enable = true;
    config.systemd.services.llama-swap.path = [ config.hardware.nvidia.package.bin ];
    stateDirectory = "/data/slopkiddy";
    volumes = {
      "/var/lib/slopkiddy" = "/data/slopkiddy/var/lib/slopkiddy";
    };
    bindMounts."/models" = {
      hostPath = models;
      isReadOnly = true;
    };
  };

  systemd.tmpfiles.rules = map (dir: "d ${models}${dir} 0755 ${owner} -") [
    ""
    "/audio"
    "/text"
    "/images"
    "/images/diffusion_models"
    "/images/text_encoders"
    "/images/vae"
  ];
}
