{
  lib,
  pkgs,
  ...
}:
let
  stateDirectory = "slopkiddy";
  dataDir = "/var/lib/${stateDirectory}";
  command =
    executable: settings:
    lib.escapeShellArgs (
      [ executable ]
      ++ lib.cli.toCommandLine (name: {
        option = "--${name}";
        sep = null;
        explicitBool = false;
      }) settings
    );
  textModels = lib.mapAttrs (_: model: {
    cmd = command (lib.getExe' pkgs.llama-cpp "llama-server") (
      {
        port = "\${PORT}";
        fit-target = 2048;
        load-mode = "none";
      }
      // model.settings
    );
    capabilities.context = model.contextWindow;
  }) (import ./models.nix { inherit lib; });
  sdServer = {
    listen-port = "\${PORT}";
    cors-origins = "https://slopkiddy.teiss.org";
    diffusion-model = "/models/images/diffusion_models/qwen-image-2.1-turbo.safetensors";
    vae = "/models/images/vae/qwen_image_2.1_vae_bf16.safetensors";
    llm = "/models/images/text_encoders/qwen-image-2.1-turbo-text.safetensors";
    sigmas = "qwen-image-2.1-turbo";
    steps = 8;
    cfg-scale = "1.0";
    sampling-method = "euler";
    width = 1024;
    height = 1024;
    offload-to-cpu = true;
  };
in
{
  services.llama-swap = {
    enable = true;
    listenAddress = "0.0.0.0";
    port = 8082;
    settings = {
      healthCheckTimeout = 600;
      globalTTL = 600;
      store.path = "activity.sqlite";
      models = textModels // {
        "Qwen-Image-2.1-Turbo" = {
          cmd = command (lib.getExe' pkgs.pkgsCuda.stable-diffusion-cpp "sd-server") sdServer;
          checkEndpoint = "/v1/models";
          capabilities.out = [ "image" ];
        };
      };
    };
  };
  users.groups.slopkiddy = { };
  users.users.slopkiddy = {
    isSystemUser = true;
    group = "slopkiddy";
    home = dataDir;
  };
  systemd.services.llama-swap = {
    environment = {
      XDG_CACHE_HOME = lib.mkForce "${dataDir}/cache";
      LD_LIBRARY_PATH = "/run/opengl-driver/lib";
    };
    serviceConfig = {
      DynamicUser = lib.mkForce false;
      User = "slopkiddy";
      StateDirectory = stateDirectory;
      WorkingDirectory = lib.mkForce dataDir;
      TimeoutStopSec = 60;
      # Spawned CUDA children need writable/executable mappings for NVIDIA driver/PTX JIT.
      MemoryDenyWriteExecute = lib.mkForce false;
    };
  };
}
