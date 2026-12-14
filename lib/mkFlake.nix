{ inputs }:
let
  lib = inputs.nixpkgs.lib;

  discoverModules =
    path:
    let
      entries = lib.filterAttrs (
        name: type:
        (type == "regular" && lib.hasSuffix ".nix" name)
        || (type == "directory" && builtins.pathExists (path + "/${name}/default.nix"))
      ) (builtins.readDir path);
    in
    lib.mapAttrs' (name: _: {
      name = lib.removeSuffix ".nix" name;
      value = path + "/${name}";
    }) entries;

  modulesWithProfiles =
    path: discoverModules path // { profiles = discoverModules (path + "/profiles"); };
in
{
  overlays.default =
    _: prev:
    lib.mapAttrs (
      name: path:
      # A package that overrides its nixpkgs namesake receives the original.
      prev.callPackage path (
        lib.optionalAttrs (lib.functionArgs (import path) ? ${name}) { ${name} = prev.${name}; }
      )
    ) (discoverModules ../packages);
  lib.keys = import ./keys.nix;
  lib.secrets = import ./secrets.nix { inherit lib; };
  lib.commonModules = modulesWithProfiles ../modules/common;
  darwinModules = modulesWithProfiles ../modules/darwin;
  nixosModules = modulesWithProfiles ../modules/nixos;
  homeModules = modulesWithProfiles ../modules/home;
}
// import ./hosts.nix { inherit inputs; }
// import ./tools.nix { inherit inputs discoverModules; }
