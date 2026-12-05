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
    pkgs.runCommand "${name}.age" { nativeBuildInputs = [ pkgs.age ]; } ''
      printf %s ${lib.escapeShellArg text} | age -r "$(age-keygen -y ${identity})" -o $out
    '';
}
