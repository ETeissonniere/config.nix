{ inputs }:
let
  lib = inputs.nixpkgs.lib;
  self = inputs.self;

  hostDirs = lib.attrNames (
    lib.filterAttrs (_: type: type == "directory") (builtins.readDir ../../hosts)
  );
  darwinNames = lib.attrNames self.darwinConfigurations;
  nixosNames = lib.attrNames self.nixosConfigurations;
in
{
  testHostDiscoveryCoversAllHostDirectoriesDisjointly = {
    expr = {
      discovered = lib.sort lib.lessThan (darwinNames ++ nixosNames);
      overlap = lib.intersectLists darwinNames nixosNames;
    };
    expected = {
      discovered = lib.sort lib.lessThan hostDirs;
      overlap = [ ];
    };
  };

  testChibaDnsAnswersProxiedHostnamesWithTheirHostsLanName = {
    expr =
      lib.filter
        (
          rewrite:
          !lib.hasInfix "name exact ${rewrite}" self.nixosConfigurations.chiba.config.containers.coredns.config.services.coredns.config
        )
        [
          "auth.teiss.org chiba.local"
          "openwebui.teiss.org straylight.local"
          "t3.teiss.org straylight.local"
          "photos.teiss.org dixie.local"
          "files.teiss.org dixie.local"
          "cache.teiss.org dixie.local"
          "metrics.teiss.org dixie.local"
          "nas.teiss.org dixie.local"
          "gitea.teiss.org dixie.local"
        ];
    expected = [ ];
  };

}
