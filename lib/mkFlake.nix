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
    ) (discoverModules ../packages)
    // {
      # nix-update 1.16 reports Git source paths before Nix writes them to the store.
      nix-update = prev.nix-update.overrideAttrs (old: {
        postPatch =
          (old.postPatch or "")
          + lib.optionalString (lib.versionOlder old.version "1.17") ''
            substituteInPlace nix_update/options.py \
              --replace-fail '["nix", "flake", "metadata", "--json"]' '["nix", "flake", "prefetch", "--json", "."]' \
              --replace-fail 'metadata.get("path")' 'metadata.get("storePath")'
          '';
      });
    };
  lib.keys = import ./keys.nix;
  lib.secrets = import ./secrets.nix { inherit lib; };
  lib.darwin.decryptAgeSePassword = import ./darwin/decrypt-age-se-password.nix;
  lib.commonModules = discoverModules ../modules/common // {
    profiles = discoverModules ../modules/common/profiles;
  };
  darwinModules = discoverModules ../modules/darwin // {
    profiles = discoverModules ../modules/darwin/profiles;
  };
  nixosModules = discoverModules ../modules/nixos // {
    profiles = discoverModules ../modules/nixos/profiles;
  };
  homeModules = discoverModules ../modules/home // {
    profiles = discoverModules ../modules/home/profiles;
  };
}
// import ./hosts.nix { inherit inputs; }
// import ./tools.nix { inherit inputs discoverModules; }
