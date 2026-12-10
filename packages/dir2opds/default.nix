{
  lib,
  buildGoModule,
  fetchFromGitHub,
  nix-update-script,
}:
buildGoModule (finalAttrs: {
  pname = "dir2opds";
  version = "1.12.4";

  src = fetchFromGitHub {
    owner = "dubyte";
    repo = "dir2opds";
    tag = "v${finalAttrs.version}";
    hash = "sha256-8y18vzMtBTHBJrQQBMBvcaDIaKzv2deDtkHEczWgw5I=";
  };
  vendorHash = "sha256-e4U/hcak9Fn8qssa6W/iY83SYFrMG7EX1QZoEQcLTjE=";

  passthru.updateScript = nix-update-script {
    attrPath = "dir2opds";
    extraArgs = [
      "--flake"
      "--override-filename"
      "packages/dir2opds/default.nix"
    ];
  };

  meta = {
    description = "Serves a directory of books as an OPDS catalog";
    homepage = "https://github.com/dubyte/dir2opds";
    license = lib.licenses.gpl3Only;
    mainProgram = "dir2opds";
  };
})
