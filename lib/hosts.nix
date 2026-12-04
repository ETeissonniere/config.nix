{ inputs }:
let
  lib = inputs.nixpkgs.lib;

  directories = path: lib.filterAttrs (_: type: type == "directory") (builtins.readDir path);

  darwinHosts = lib.filterAttrs (
    hostName: _: builtins.pathExists (../hosts + "/${hostName}/darwin-configuration.nix")
  ) (directories ../hosts);

  nixosHosts = lib.filterAttrs (
    hostName: _: builtins.pathExists (../hosts + "/${hostName}/configuration.nix")
  ) (directories ../hosts);

  discoverUsers =
    hostName:
    let
      usersPath = ../hosts + "/${hostName}/users";
      users = lib.filterAttrs (
        username: _: builtins.pathExists (usersPath + "/${username}/home-configuration.nix")
      ) (if builtins.pathExists usersPath then directories usersPath else { });
    in
    lib.mapAttrs (username: _: usersPath + "/${username}/home-configuration.nix") users;

in
{
  darwinConfigurations = lib.mapAttrs (
    hostName: _:
    inputs.nix-darwin.lib.darwinSystem {
      specialArgs = { inherit inputs hostName; };
      modules = [
        inputs.agenix.darwinModules.default
        inputs.agenix-rekey.darwinModules.default
        inputs.self.lib.commonModules.profiles.base
        { nixpkgs.overlays = [ inputs.self.overlays.default ]; }
        inputs.self.darwinModules.profiles.base
        (../hosts + "/${hostName}/darwin-configuration.nix")
        inputs.home-manager.darwinModules.home-manager
        { home-manager.users = discoverUsers hostName; }
        inputs.self.lib.commonModules.secrets
      ];
    }
  ) darwinHosts;

  nixosConfigurations = lib.mapAttrs (
    hostName: _:
    inputs.nixpkgs.lib.nixosSystem {
      specialArgs = { inherit inputs hostName; };
      modules = [
        inputs.agenix.nixosModules.default
        inputs.agenix-rekey.nixosModules.default
        inputs.self.lib.commonModules.profiles.base
        { nixpkgs.overlays = [ inputs.self.overlays.default ]; }
        (../hosts + "/${hostName}/configuration.nix")
        {
          # Native containers evaluate a separate nixpkgs instance.
          options.containers = lib.mkOption {
            type = lib.types.attrsOf (
              lib.types.submodule {
                config.config.nixpkgs.overlays = [ inputs.self.overlays.default ];
              }
            );
          };
        }
        inputs.home-manager.nixosModules.home-manager
        { home-manager.users = discoverUsers hostName; }
        inputs.self.lib.commonModules.secrets
      ];
    }
  ) nixosHosts;

  configurationPaths =
    lib.mapAttrs (_: host: host.system.drvPath) inputs.self.darwinConfigurations
    // lib.mapAttrs (
      _: host: host.config.system.build.toplevel.drvPath
    ) inputs.self.nixosConfigurations;

  deploy.nodes = lib.mapAttrs (hostName: host: {
    hostname = "${hostName}.lan.teiss.org";
    sshUser = host.config.me.username;
    # Activation waits for in-place guest switches, which may take up to five minutes.
    activationTimeout = 600;
    profiles.system = {
      # System activation requires sudo; SSH still uses the primary user's account.
      user = "root";
      path = inputs.deploy-rs.lib.${host.pkgs.stdenv.hostPlatform.system}.activate.nixos host;
    };
  }) inputs.self.nixosConfigurations;
}
