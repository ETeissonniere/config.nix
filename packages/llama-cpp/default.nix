{
  lib,
  stdenv,
  llama-cpp,
  fetchFromGitHub,
  cudaPackages,
  npmHooks,
  nix-update-script,
}:
let
  cudaSupport = stdenv.hostPlatform.isx86_64 && stdenv.hostPlatform.isLinux;
in
(llama-cpp.override { inherit cudaSupport; }).overrideAttrs (
  finalAttrs: old:
  let
    tagged = lib.hasPrefix "b" finalAttrs.version;
  in
  {
    # Inkling 2 Mini requires #32694, #32704 and the DSpark drafter from #32218.
    # Retain the existing CUDA derivation until the updater advances to a tag.
    version = "1.0.0-unstable-2026-11-24";
    src = fetchFromGitHub {
      owner = "ggml-org";
      repo = "llama.cpp";
      rev = if tagged then finalAttrs.version else "33aeb17f85869279e3821f746bc645357139bc2c";
      hash = "sha256-cgoP9D9uIn0gBtRGI8yDRHClC8T1f2j+K88KmaO5ypU=";
    };

    # Slopkiddy uses Open WebUI. Skip building and downloading the bundled UI.
    npmDeps = null;
    nativeBuildInputs = lib.remove npmHooks.npmConfigHook old.nativeBuildInputs;
    preConfigure = "";
    cmakeFlags = old.cmakeFlags ++ [
      (lib.cmakeBool "LLAMA_USE_PREBUILT_UI" false)
      # The upstream recipe hardcodes v1.0.0 metadata. Later flags win.
      (lib.cmakeFeature "LLAMA_BUILD_NUMBER" (
        if tagged then lib.removePrefix "b" finalAttrs.version else "12720"
      ))
      (lib.cmakeFeature "LLAMA_BUILD_COMMIT" (builtins.substring 0 7 finalAttrs.src.rev))
    ];
    # llama.cpp includes nvml.h and loads the driver's libnvidia-ml at runtime.
    buildInputs = old.buildInputs ++ lib.optional cudaSupport cudaPackages.cuda_nvml_dev;

    passthru = (old.passthru or { }) // {
      updateScript = nix-update-script {
        attrPath = "llama-cpp";
        extraArgs = [
          "--flake"
          "--override-filename"
          "packages/llama-cpp/default.nix"
          "--version-regex"
          "(b[0-9]+)"
        ];
      };
    };
  }
)
