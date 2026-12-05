{ inputs }:
let
  lib = inputs.nixpkgs.lib;

  directories = path: lib.filterAttrs (_: type: type == "directory") (builtins.readDir path);

  directoriesWith =
    file: path:
    lib.mapAttrs (name: _: path + "/${name}") (
      lib.filterAttrs (name: _: builtins.pathExists (path + "/${name}/${file}")) (
        if builtins.pathExists path then directories path else { }
      )
    );

  darwinHosts = directoriesWith "darwin-configuration.nix" ../hosts;
  nixosHosts = directoriesWith "configuration.nix" ../hosts;

  discoverUsers =
    directory:
    lib.mapAttrs (_: user: user + "/home-configuration.nix") (
      directoriesWith "home-configuration.nix" (directory + "/users")
    );

  discoverGuests = hostDirectory: directoriesWith "configuration.nix" (hostDirectory + "/containers");

  guestsModule = hostDirectory: {
    imports = lib.attrValues (discoverGuests hostDirectory);
    containers = lib.mapAttrs (
      _: directory:
      let
        users = discoverUsers directory;
      in
      {
        config = {
          imports = [
            (directory + "/configuration.nix")
          ]
          ++ lib.optional (users != { }) inputs.home-manager.nixosModules.home-manager;
        }
        // lib.optionalAttrs (users != { }) { home-manager.users = users; };
      }
    ) (discoverGuests hostDirectory);
  };

  hostSystems = lib.mapAttrs (
    hostName: hostDirectory:
    inputs.nixpkgs.lib.nixosSystem {
      specialArgs = { inherit inputs hostName; };
      modules = [
        inputs.agenix.nixosModules.default
        inputs.agenix-rekey.nixosModules.default
        inputs.self.lib.commonModules.profiles.base
        { nixpkgs.overlays = [ inputs.self.overlays.default ]; }
        (hostDirectory + "/configuration.nix")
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
        { home-manager.users = discoverUsers hostDirectory; }
        inputs.self.lib.commonModules.secrets
        (guestsModule hostDirectory)
      ];
    }
  ) nixosHosts;

in
{
  darwinConfigurations = lib.mapAttrs (
    hostName: hostDirectory:
    inputs.nix-darwin.lib.darwinSystem {
      specialArgs = { inherit inputs hostName; };
      modules = [
        inputs.agenix.darwinModules.default
        inputs.agenix-rekey.darwinModules.default
        inputs.self.lib.commonModules.profiles.base
        { nixpkgs.overlays = [ inputs.self.overlays.default ]; }
        inputs.self.darwinModules.profiles.base
        (hostDirectory + "/darwin-configuration.nix")
        inputs.home-manager.darwinModules.home-manager
        { home-manager.users = discoverUsers hostDirectory; }
        inputs.self.lib.commonModules.secrets
      ];
    }
  ) darwinHosts;

  nixosConfigurations = hostSystems;

  deploy.nodes = lib.mapAttrs (hostName: host: {
    hostname = "${hostName}.lan.teiss.org";
    sshUser = host.config.me.username;
    # Activation waits for in-place guest switches, which may take up to five minutes.
    activationTimeout = 600;
    # System activation requires sudo; SSH still uses the primary user's account.
    profiles.system = {
      user = "root";
      path = inputs.deploy-rs.lib.${host.pkgs.stdenv.hostPlatform.system}.activate.nixos host;
    };
  }) hostSystems;
}
