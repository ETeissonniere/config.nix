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
  llamaServer = {
    host = "127.0.0.1";
    port = 8081;
    # Explicit presets give models short names; context in each name is per slot.
    models-preset = pkgs.writeText "slopkiddy-models.ini" ''
      version = 1

      ${lib.concatStringsSep "\n" (lib.mapAttrsToList modelPresets (import ./models.nix))}
    '';
    models-max = 1;
    jinja = true;
    # No global parallel: router arguments override each preset's own slot count.
    # Keep preset context sizes fixed while auto-fitting GPU offloading.
    fit = "on";
    fit-ctx = 32768;
    fit-target = 2048;
    load-mode = "none";
  };
  sdServer = {
    listen-ip = "127.0.0.1";
    listen-port = 8189;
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
  modelPresets =
    name:
    {
      directory,
      model,
      mmproj,
      draft ? null,
      settings,
      presets,
    }:
    let
      file = fileName: "/models/text/${directory}/${fileName}";
    in
    lib.concatMapStringsSep "\n" (preset: ''
      [${name}-${toString preset.context}K]
      model = ${file model}
      mmproj = ${file mmproj}
      ${lib.optionalString (draft != null) "spec-draft-model = ${file draft}"}
      parallel = ${toString preset.slots}
      ctx-size = ${toString (preset.context * 1024 * preset.slots)}
      ${settings}${preset.settings}
    '') presets;
in
{
  services.llama-swap = {
    enable = true;
    listenAddress = "0.0.0.0";
    port = 8082;
    settings = {
      healthCheckTimeout = 600;
      globalTTL = 600;
      models = {
        text = {
          unlisted = true;
          cmd = command (lib.getExe' pkgs.pkgsCuda.llama-cpp "llama-server") llamaServer;
          proxy = "http://127.0.0.1:${toString llamaServer.port}";
        };
        images = {
          unlisted = true;
          cmd = command (lib.getExe' pkgs.pkgsCuda.stable-diffusion-cpp "sd-server") sdServer;
          proxy = "http://127.0.0.1:${toString sdServer.listen-port}";
          checkEndpoint = "/v1/models";
        };
      };
      groups.gpu = {
        swap = true;
        exclusive = true;
        members = [
          "text"
          "images"
        ];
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
      HOME = dataDir;
      XDG_CACHE_HOME = lib.mkForce "${dataDir}/cache";
      LD_LIBRARY_PATH = "/run/opengl-driver/lib";
    };
    serviceConfig = {
      DynamicUser = lib.mkForce false;
      User = "slopkiddy";
      Group = "slopkiddy";
      StateDirectory = stateDirectory;
      WorkingDirectory = lib.mkForce dataDir;
      KillMode = "control-group";
      TimeoutStopSec = 60;
      # Spawned CUDA children need writable/executable mappings for NVIDIA driver/PTX JIT.
      MemoryDenyWriteExecute = lib.mkForce false;
    };
  };
}
