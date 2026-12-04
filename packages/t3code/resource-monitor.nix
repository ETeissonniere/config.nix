{
  lib,
  rustPlatform,
  src,
  version,
}:

rustPlatform.buildRustPackage {
  pname = "t3code-resource-monitor";
  inherit src version;

  sourceRoot = "${src.name}/native/resource-monitor";

  cargoHash = "sha256-QartZALjE2BxgfKcV3CJjtG6oSNE/Vcbz2ESx1UrRbk=";

  meta = {
    description = "Native resource diagnostics sidecar for T3 Code";
    homepage = "https://github.com/pingdotgg/t3code";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "t3-resource-monitor";
  };
}
