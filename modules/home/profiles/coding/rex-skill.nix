{ inputs, pkgs, ... }:
let
  rex = inputs.rex.packages.${pkgs.stdenv.hostPlatform.system}.rex;
in
{
  programs.ai.skills.rex = pkgs.runCommand "rex-skill" { } ''
    HOME=$TMPDIR ${rex}/bin/rex --autostart=false skill setup
    cp -r $TMPDIR/.agents/skills/rex $out
  '';
}
