# Real agenix decrypting with a throwaway key generated at build time, so VM tests need no host keys.
{ lib, pkgs, ... }:
let
  identity = pkgs.runCommand "test-age-identity" {
    nativeBuildInputs = [ pkgs.age ];
  } "age-keygen -o $out";
in
{
  age.identityPaths = [ "${identity}" ];
  _module.args.encryptTestSecret =
    name: text:
    # Container secrets are named after the file, so keep it as the store path's last component.
    "${
      pkgs.runCommand "test-secret" { nativeBuildInputs = [ pkgs.age ]; } ''
        mkdir $out
        printf %s ${lib.escapeShellArg text} | age -r "$(age-keygen -y ${identity})" -o $out/${name}.age
      ''
    }/${name}.age";
}
