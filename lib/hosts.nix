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

  guestHosts = lib.concatMapAttrs (
    hostName: hostDirectory: lib.mapAttrs (_: _: hostName) (discoverGuests hostDirectory)
  ) nixosHosts;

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

  guestContainer = guestName: hostSystems.${guestHosts.${guestName}}.config.containers.${guestName};

  deployNode = hostName: profile: {
    hostname = "${hostName}.lan.teiss.org";
    sshUser = hostSystems.${hostName}.config.me.username;
    # Activation waits for in-place guest switches, which may take up to five minutes.
    activationTimeout = 600;
    # System activation requires sudo; SSH still uses the primary user's account.
    profiles.system = profile // {
      user = "root";
    };
  };

in
assert lib.assertMsg (
  lib.intersectAttrs nixosHosts guestHosts == { }
) "Guest names must differ from host names; both are deploy targets.";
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

  # Every target `just check`, `just build` and `just deploy` accept, and where it is deployed.
  targets =
    lib.mapAttrs (name: host: {
      kind = "darwin";
      host = name;
      address = "${name}.local";
      profile = "/run/current-system";
      system = host.system;
    }) inputs.self.darwinConfigurations
    // lib.mapAttrs (name: node: {
      kind = if guestHosts ? ${name} then "guest" else "nixos";
      host = guestHosts.${name} or name;
      address = node.hostname;
      profile = node.profiles.system.profilePath or "/nix/var/nix/profiles/system";
      system = node.profiles.system.path;
    }) inputs.self.deploy.nodes;

  deploy.nodes =
    lib.mapAttrs (
      hostName: host:
      deployNode hostName {
        path = inputs.deploy-rs.lib.${host.pkgs.stdenv.hostPlatform.system}.activate.nixos host;
      }
    ) hostSystems
    // lib.mapAttrs (
      guestName: hostName:
      deployNode hostName {
        profilePath = "/nix/var/nix/profiles/per-container/${guestName}/system";
        path = (guestContainer guestName).activatable;
      }
    ) guestHosts;
}
