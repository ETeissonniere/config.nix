# Encrypted secrets under secrets/, by directory (a host or shared) and then by secret name.
{ lib }:
let
  ageFiles =
    directory:
    lib.mapAttrs' (file: _: lib.nameValuePair (lib.removeSuffix ".age" file) (directory + "/${file}")) (
      lib.filterAttrs (file: type: type == "regular" && lib.hasSuffix ".age" file) (
        builtins.readDir directory
      )
    );
in
lib.mapAttrs (directory: _: ageFiles (../secrets + "/${directory}")) (
  lib.filterAttrs (
    directory: type:
    type == "directory"
    && !lib.elem directory [
      "recipients"
      "rekeyed"
    ]
  ) (builtins.readDir ../secrets)
)
