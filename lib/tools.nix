{ inputs, discoverModules }:
let
  lib = inputs.nixpkgs.lib;
  systems = [
    "aarch64-darwin"
    "aarch64-linux"
    "x86_64-linux"
  ];

  macIdentities = lib.unique (
    lib.mapAttrsToList (
      _: host: "${host.config.users.users.${host.config.me.username}.home}/.config/age/identity.key"
    ) inputs.self.darwinConfigurations
  );

  tests = lib.genAttrs systems (
    system:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
    in
    lib.mapAttrs (
      name: path:
      pkgs.testers.runNixOSTest {
        imports = [
          {
            name = lib.mkDefault name;
            globalTimeout = lib.mkDefault 300;
            defaults.virtualisation.memorySize = lib.mkDefault 512;
          }
          (import path { inherit pkgs; })
        ];
      }
    ) (discoverModules ../tests/vm)
  );

  stateVersions = import ./state-versions.nix;
  withPinnedStateVersion =
    name: host: check:
    let
      actual = {
        system = host.config.system.stateVersion;
        home = lib.mapAttrs (_: user: user.home.stateVersion) host.config.home-manager.users;
      };
    in
    assert lib.assertMsg (actual == stateVersions.${name} or null)
      "${name} has stateVersion ${builtins.toJSON actual}, which differs from lib/state-versions.nix. Keep the installed value; a new host records its own there.";
    check;

in
{
  hostChecks =
    lib.mapAttrs (
      name: host: withPinnedStateVersion name host host.system
    ) inputs.self.darwinConfigurations
    // lib.mapAttrs (
      name: node:
      withPinnedStateVersion name inputs.self.nixosConfigurations.${name} node.profiles.system.path
    ) inputs.self.deploy.nodes;

  unitTests = lib.mapAttrs (_: path: import path { inherit inputs; }) (discoverModules ../tests/unit);

  checks = lib.genAttrs systems (
    system:
    tests.${system}
    // lib.mapAttrs' (name: lib.nameValuePair "host-${name}") (
      lib.filterAttrs (_: check: check.system == system) inputs.self.hostChecks
    )
  );

  packages = lib.genAttrs systems (
    system:
    let
      pkgs = import inputs.nixpkgs {
        inherit system;
        config.allowUnfree = true;
        overlays = [ inputs.self.overlays.default ];
      };
      tools = inputs.self.agenix-rekey.${system};
    in
    {
      agenix-edit-view = tools.edit-view;
      agenix-rekey = tools.rekey;
      deploy-rs = inputs.deploy-rs.packages.${system}.default;
      nixos-anywhere = inputs.nixos-anywhere.packages.${system}.default;
      tests = pkgs.linkFarm "tests" tests.${system};
    }
    // lib.getAttrs (lib.attrNames (discoverModules ../packages)) pkgs
  );

  apps = lib.mapAttrs (
    system: packages:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      updatable = lib.filterAttrs (
        _: package: lib.meta.availableOn pkgs.stdenv.hostPlatform package && package ? updateScript
      ) (lib.getAttrs (lib.attrNames (discoverModules ../packages)) packages);
    in
    lib.mapAttrs' (
      name: package:
      lib.nameValuePair "update-${name}" {
        type = "app";
        meta.description = "Update the pinned source and dependencies for ${name}";
        program = "${pkgs.writeShellScript "update-${name}" (
          lib.escapeShellArgs (lib.toList package.updateScript)
        )}";
      }
    ) updatable
  ) inputs.self.packages;

  agenix-rekey = inputs.agenix-rekey.configure {
    userFlake = inputs.self;
    inherit (inputs.self) nixosConfigurations darwinConfigurations;
    # Use Go age for the post-quantum recipients used throughout this repo.
    agePackage = pkgs: pkgs.age;
    # Rekeying runs on a Mac as its primary user, with that Mac's Secure Enclave identity.
    extraDecryptionArgs = lib.concatMap (identity: [
      "-i"
      identity
    ]) macIdentities;
  };

  formatter = lib.genAttrs systems (system: inputs.nixpkgs.legacyPackages.${system}.nixfmt-tree);
}
