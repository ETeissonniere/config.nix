{
  config,
  lib,
  pkgs,
  ...
}:
let
  modelPresets =
    name:
    {
      directory,
      model,
      mmproj ? null,
      draft ? null,
      settings ? "",
      presets ? [
        { context = 32; }
        { context = 128; }
      ],
    }:
    let
      file = fileName: "/models/text/${directory}/${fileName}";
    in
    lib.concatMapStringsSep "\n" (
      {
        context,
        slots ? 2,
        ...
      }@preset:
      ''
        [${name}-${toString context}K]
        model = ${file model}
        ${lib.optionalString (mmproj != null) "mmproj = ${file mmproj}"}
        ${lib.optionalString (draft != null) "spec-draft-model = ${file draft}"}
        parallel = ${toString slots}
        ctx-size = ${toString (context * 1024 * slots)}
        ${settings}${preset.settings or ""}
      ''
    ) presets;
in
{
  services.llama-cpp.settings = {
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
    # Anonymous host allocations avoid mmap page-fault overhead on CPU-resident
    # experts while keeping lazy disk reads for large per-layer embeddings.
    load-mode = "none";
  };
  services.llama-swap = {
    enable = true;
    listenAddress = "127.0.0.1";
    port = 8082;
    stateDirectory = "slopkiddy";
    settings = {
      healthCheckTimeout = 600;
      globalTTL = 600;
      models = {
        text = {
          unlisted = true;
          cmd = config.services.llama-cpp.command;
          proxy = "http://127.0.0.1:${toString config.services.llama-cpp.settings.port}";
        };
        images = {
          unlisted = true;
          cmd = config.services.stable-diffusion-cpp.command;
          proxy = "http://127.0.0.1:${toString config.services.stable-diffusion-cpp.settings.listen-port}";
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
  services.stable-diffusion-cpp.settings = {
    listen-ip = "127.0.0.1";
    listen-port = 8189;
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
  users.groups.slopkiddy = { };
  users.users.slopkiddy = {
    isSystemUser = true;
    group = "slopkiddy";
    home = "/var/lib/slopkiddy";
  };
  systemd.services.llama-swap.serviceConfig = {
    DynamicUser = lib.mkForce false;
    User = "slopkiddy";
    Group = "slopkiddy";
  };
}
