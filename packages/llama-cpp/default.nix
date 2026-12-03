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
    # Inkling 2 Mini requires #32694, #32704 and the DSpark drafter from #32218,
    # all present from b12720. Flash attention for it needs #33053 and #33063 (b12949).
    version = "b12949";
    src = fetchFromGitHub {
      owner = "ggml-org";
      repo = "llama.cpp";
      rev = finalAttrs.version;
      hash = "sha256-9Vv906b9xziFrxWP+CWqX/J1cjfRKr1ZBkWEVcj9+d4=";
    };

    # Upstream moved the bundled chat UI to ui/, which the nixpkgs recipe cannot build.
    # Slopkiddy uses Open WebUI, so skip the UI and its download fallback.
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
