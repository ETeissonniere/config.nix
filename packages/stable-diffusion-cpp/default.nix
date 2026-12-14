{
  lib,
  stdenv,
  stable-diffusion-cpp,
  fetchFromGitHub,
  nix-update-script,
}:
let
  cudaSupport = stdenv.hostPlatform.isx86_64 && stdenv.hostPlatform.isLinux;
in
(stable-diffusion-cpp.override { inherit cudaSupport; }).overrideAttrs (
  finalAttrs: old: {
    version = "master-1247-bb5af6a";
    src = fetchFromGitHub {
      owner = "leejet";
      repo = "stable-diffusion.cpp";
      tag = finalAttrs.version;
      hash = "sha256-ejAvgmJLGxobFYnJgEjcpfQKY/Opd94byL6i8qaASkQ=";
      fetchSubmodules = true;
    };
    # CUDA builds exceed hosted CI runners.
    meta = old.meta // lib.optionalAttrs cudaSupport { hydraPlatforms = [ ]; };

    passthru = (old.passthru or { }) // {
      updateScript = nix-update-script {
        attrPath = "stable-diffusion-cpp";
        extraArgs = [
          "--flake"
          "--override-filename"
          "packages/stable-diffusion-cpp/default.nix"
          "--version-regex"
          "(master-[0-9]+-[0-9a-f]+)"
        ];
      };
    };
  }
)
