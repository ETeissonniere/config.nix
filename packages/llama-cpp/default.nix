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
  finalAttrs: old: {
    version = "b13046";
    src = fetchFromGitHub {
      owner = "ggml-org";
      repo = "llama.cpp";
      rev = finalAttrs.version;
      hash = "sha256-WPPW+4lF7RfmoKMOJi9l3/VHCU9kp3K0tfb2GmDGK0w=";
    };

    # Skip the chat UI: upstream moved it to ui/ (broken in nixpkgs) and Slopkiddy uses Open WebUI.
    npmDeps = null;
    nativeBuildInputs = lib.remove npmHooks.npmConfigHook old.nativeBuildInputs;
    preConfigure = "";
    cmakeFlags = old.cmakeFlags ++ [
      (lib.cmakeBool "LLAMA_USE_PREBUILT_UI" false)
      # The upstream recipe hardcodes v1.0.0 metadata. Later flags win.
      (lib.cmakeFeature "LLAMA_BUILD_NUMBER" (lib.removePrefix "b" finalAttrs.version))
      # Release tags carry no commit hash here; the tag identifies the build.
      (lib.cmakeFeature "LLAMA_BUILD_COMMIT" finalAttrs.version)
    ];
    # llama.cpp includes nvml.h and loads the driver's libnvidia-ml at runtime.
    buildInputs = old.buildInputs ++ lib.optional cudaSupport cudaPackages.cuda_nvml_dev;
    # CUDA builds exceed hosted CI runners.
    meta = old.meta // lib.optionalAttrs cudaSupport { hydraPlatforms = [ ]; };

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
