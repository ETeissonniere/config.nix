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

  testDeployNodesCoverHostsAndTheirGuests = {
    expr = lib.mapAttrs (name: node: {
      inherit (node) hostname sshUser;
      profileUser = node.profiles.system.user;
    }) self.deploy.nodes;
    expected = lib.concatMapAttrs (
      name: host:
      lib.genAttrs
        (
          [ name ] ++ lib.attrNames (lib.filterAttrs (_: guest: guest.separateDeploy) host.config.containers)
        )
        (_: {
          hostname = "${name}.lan.teiss.org";
          sshUser = host.config.me.username;
          profileUser = "root";
        })
    ) self.nixosConfigurations;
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
        ];
    expected = [ ];
  };

  testConfigurationPathsCoverAllHosts = {
    expr = lib.sort lib.lessThan (lib.attrNames self.configurationPaths);
    expected = lib.sort lib.lessThan (darwinNames ++ nixosNames);
  };
}
