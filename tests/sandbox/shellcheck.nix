{ pkgs, ... }:
let
  inherit (pkgs) lib;
  scripts = lib.fileset.toSource {
    root = ../..;
    fileset = lib.fileset.fileFilter (file: file.hasExt "sh") ../..;
  };
in
pkgs.runCommand "shellcheck" { nativeBuildInputs = [ pkgs.shellcheck ]; } ''
  find ${scripts} -name '*.sh' -exec shellcheck --shell=bash {} +
  touch $out
''
