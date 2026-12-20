{
  lib,
  stdenv,
  llama-cpp,
  fetchFromGitHub,
  npmHooks,
  nix-update-script,
}:
let
  cudaSupport = stdenv.hostPlatform.isx86_64 && stdenv.hostPlatform.isLinux;
in
lib.warnIf (lib.versionOlder "1.2.0" llama-cpp.version)
  "nixpkgs llama-cpp (${llama-cpp.version}) is newer than 1.2.0; drop packages/llama-cpp and switch slopkiddy back to pkgs.pkgsCuda.llama-cpp if it includes NemoChonk"
  (
    (llama-cpp.override { inherit cudaSupport; }).overrideAttrs (
      finalAttrs: old: {
        version = "b13544";
        src = fetchFromGitHub {
          owner = "ggml-org";
          repo = "llama.cpp";
          rev = finalAttrs.version;
          hash = "sha256-0fPBAebn5V8D954P4PUiwDVL8+VmlG0/DLkDwwspaUU=";
        };

        npmDeps = null;
        nativeBuildInputs = lib.remove npmHooks.npmConfigHook old.nativeBuildInputs;
        preConfigure = "";
        cmakeFlags =
          old.cmakeFlags
          ++ [
            (lib.cmakeBool "LLAMA_USE_PREBUILT_UI" false)
            (lib.cmakeFeature "LLAMA_BUILD_NUMBER" (lib.removePrefix "b" finalAttrs.version))
            (lib.cmakeFeature "LLAMA_BUILD_COMMIT" finalAttrs.version)
          ]
          ++ lib.optional cudaSupport (lib.cmakeFeature "CMAKE_CUDA_ARCHITECTURES" "89");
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
  )
