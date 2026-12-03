{
  config,
  lib,
  pkgs,
  ...
}:
let
  parallel = 2;
  modelPresets =
    {
      name,
      directory,
      model,
      mmproj ? null,
      slots ? parallel,
      settings ? "",
      contexts ? [
        32
        128
      ],
    }:
    lib.concatMapStringsSep "\n" (context: ''
      [${name}-${toString context}K]
      model = /models/text/${directory}/${model}
      ${lib.optionalString (mmproj != null) "mmproj = /models/text/${directory}/${mmproj}"}
      parallel = ${toString slots}
      ctx-size = ${toString (context * 1024 * slots)}
      ${settings}
    '') contexts;
  inklingPresets =
    {
      slots,
      contexts,
      settings ? "",
    }:
    modelPresets {
      name = "Inkling-2-Mini";
      # Unsloth's Mainline_Support layout, renamed from .gguf_file to .gguf.
      directory = "Inkling-2-Mini-UD-Q4_K_XL";
      model = "Inkling-2-Mini-UD-Q4_K_XL.gguf";
      mmproj = "mmproj-F16.gguf";
      inherit slots contexts;
      settings = ''
        temp = 1.0
        top-p = 1.0
        top-k = 0
        min-p = 0.0
        flash-attn = on
        cache-type-k = q8_0
        cache-type-v = q8_0
        spec-type = draft-dspark
        spec-draft-model = /models/text/Inkling-2-Mini-UD-Q4_K_XL/dspark-Inkling-2-Mini-Q8_0.gguf
        spec-draft-n-max = 3
        spec-draft-type-k = q8_0
        spec-draft-type-v = q8_0
        ${settings}
      '';
    };
in
{
  services.llama-cpp.settings = {
    host = "127.0.0.1";
    port = 8081;
    # Explicit presets give models short names; context in each name is per slot.
    models-preset = pkgs.writeText "slopkiddy-models.ini" ''
      version = 1

      ${inklingPresets {
        # Two slots measured fastest: 50 t/s alone, 58 t/s across both.
        slots = 2;
        contexts = [ 32 ];
      }}
      ${inklingPresets {
        # Sized before flash attention, when a 128K batch-512 compute buffer outgrew the GPU;
        # not yet remeasured with it on.
        slots = 1;
        contexts = [ 128 ];
        settings = "ubatch-size = 128";
      }}
      ${modelPresets {
        name = "Nemotron-3.5-Bolt-74B";
        directory = "Nemotron-3.5-Bolt-74B-A9B";
        model = "NVIDIA-Nemotron-3.5-Bolt-74B-A9B-24GB.gguf";
        mmproj = "mmproj-NVIDIA-Nemotron-3.5-Bolt-74B-A9B-24GB.gguf";
      }}
      ${modelPresets {
        name = "Qwen3.8-27B-Q3";
        directory = "Qwen3.8-27B-Uncensored-Q3_K_M";
        model = "Qwen3.8-27B-Uncensored-Q3_K_M.gguf";
        mmproj = "mmproj-f16.gguf";
      }}
    '';
    models-max = 1;
    jinja = true;
    # No global parallel: router arguments override each preset's own slot count.
    # Keep preset context sizes fixed while auto-fitting GPU offloading.
    fit = "on";
    fit-ctx = 32768;
    fit-target = 2048;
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
