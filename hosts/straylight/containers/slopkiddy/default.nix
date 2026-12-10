{ config, inputs, ... }:
let
  models = "/data/models";
  owner = "${config.me.username} users";
in
{
  storage.datasets = {
    "data/slopkiddy" = {
      snapshots = "hourly";
      backup = true;
    };
    # Downloaded again more easily than restored.
    "data/models" = { };
  };

  containers.slopkiddy = {
    network.hostnames."openwebui.teiss.org" =
      config.containers.slopkiddy.config.services.open-webui.port;
    nvidia.enable = true;
    stateDirectory = "/data/slopkiddy";
    volumes = {
      "/var/lib/slopkiddy" = "/data/slopkiddy/var/lib/slopkiddy";
      "/var/lib/open-webui" = "/data/slopkiddy/var/lib/open-webui";
    };
    secrets.webui-environment = inputs.self.lib.secrets.straylight.webui-environment;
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
