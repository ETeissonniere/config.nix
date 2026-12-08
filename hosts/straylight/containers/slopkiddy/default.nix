{ config, inputs, ... }:
let
  models = "/data/models";
  owner = "${config.me.username} users";
in
{
  storage.datasets = {
    "data/slopkiddy".snapshots = "hourly";
    # Downloaded again more easily than restored.
    "data/models" = { };
  };
  storage.replication.datasets = [ "data/slopkiddy" ];

  containers.slopkiddy = {
    network.hostnames."openwebui.teiss.org" =
      config.containers.slopkiddy.config.services.open-webui.port;
    nvidia.enable = true;
    persistence.directory = "/data/slopkiddy";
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
