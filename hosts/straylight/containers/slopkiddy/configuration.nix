{
  lib,
  pkgs,
  ...
}:
let
  toFlags = lib.cli.toCommandLineShell (name: {
    option = "--${name}";
    sep = null;
    explicitBool = false;
  });
  dataDir = "/var/lib/slopkiddy";
in
{
  services.llama-swap = {
    enable = true;
    listenAddress = "0.0.0.0";
    settings = {
      healthCheckTimeout = 600;
      globalTTL = 600;
      store.path = "activity.sqlite";
      macros.llama-server = "${lib.getExe' pkgs.llama-cpp "llama-server"} --port \${PORT}";
      models =
        lib.mapAttrs (_: model: {
          cmd = "\${llama-server} ${toFlags model.settings}";
          capabilities.context = model.contextWindow;
        }) (import ./models.nix { inherit lib; })
        // {
          "Qwen-Image-2.1-Turbo" = {
            cmd = ''
              ${lib.getExe' pkgs.pkgsCuda.stable-diffusion-cpp "sd-server"}
              --listen-port ''${PORT}
              --cors-origins https://slopkiddy.teiss.org
              --diffusion-model /models/images/diffusion_models/qwen-image-2.1-turbo.safetensors
              --vae /models/images/vae/qwen_image_2.1_vae_bf16.safetensors
              --llm /models/images/text_encoders/qwen-image-2.1-turbo-text.safetensors
              --sigmas qwen-image-2.1-turbo
              --steps 8
              --cfg-scale 1.0
              --sampling-method euler
              --width 1024
              --height 1024
              --offload-to-cpu
            '';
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

  systemd.services.llama-swap.serviceConfig = {
    DynamicUser = lib.mkForce false;
    User = "slopkiddy";
    StateDirectory = "slopkiddy";
    WorkingDirectory = lib.mkForce dataDir;
  };
}
