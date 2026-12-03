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
  # Inkling 2 Mini needs ggml-org/llama.cpp#32694, #32704, and #32218 (DSpark drafter),
  # all merged on master. Drop once nixpkgs ships them.
  services.llama-cpp.package =
    assert lib.assertMsg (pkgs.llama-cpp.version == "1.0.0")
      "nixpkgs updated llama-cpp: drop the Inkling 2 Mini override if it has ggml-org/llama.cpp#32694, #32704 and #32218.";
    (pkgs.llama-cpp.override { cudaSupport = true; }).overrideAttrs (old: {
      version = "1.0.0-unstable-2026-11-24";
      # Master commit merging #32218 (b12720).
      src = pkgs.fetchFromGitHub {
        owner = "ggml-org";
        repo = "llama.cpp";
        rev = "33aeb17f85869279e3821f746bc645357139bc2c";
        hash = "sha256-cgoP9D9uIn0gBtRGI8yDRHClC8T1f2j+K88KmaO5ypU=";
      };
      # Master moved the bundled chat UI to ui/, which the nixpkgs recipe cannot build.
      # Open WebUI is the front end here, so skip the UI and its download fallback.
      npmDeps = null;
      nativeBuildInputs = lib.remove pkgs.npmHooks.npmConfigHook old.nativeBuildInputs;
      preConfigure = "";
      cmakeFlags = old.cmakeFlags ++ [
        (lib.cmakeBool "LLAMA_USE_PREBUILT_UI" false)
        # The recipe hardcodes v1.0.0's build info; later definitions win.
        (lib.cmakeFeature "LLAMA_BUILD_NUMBER" "12720")
        (lib.cmakeFeature "LLAMA_BUILD_COMMIT" "33aeb17")
      ];
      # Master includes nvml.h and dlopens the driver's libnvidia-ml at runtime.
      buildInputs = old.buildInputs ++ [ pkgs.cudaPackages.cuda_nvml_dev ];
    });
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
