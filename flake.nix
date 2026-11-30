{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # T3 Code 0.1.13, the first to run Antigravity in its own Auto mode. Drop once
    # https://github.com/NixOS/nixpkgs/pull/589125 reaches nixos-unstable.
    nixpkgs-t3code = {
      url = "github:iamanaws/nixpkgs/d382a8a0f1252d4bb707bec9b5781881aba75e4d";
      flake = false;
    };
    # Antigravity CLI 1.5.21, which fixes `agy acp` and idle-session stalls and speeds up Auto
    # mode's reviews of commands leaving the sandbox. Drop once nixos-unstable has 1.5.21.
    nixpkgs-antigravity = {
      url = "github:NixOS/nixpkgs/9e8b9ec557145737972d16b079bafcf9cf0efbdf";
      flake = false;
    };
    fogline = {
      url = "github:ETeissonniere/fogline";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    agenix-rekey = {
      url = "github:oddlama/agenix-rekey";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    preservation.url = "github:nix-community/preservation";
    lanzaboote = {
      url = "github:nix-community/lanzaboote";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    deploy-rs = {
      # Stay before the Darwin watcher regressions; revisit this pin after:
      # https://github.com/serokell/deploy-rs/pull/406 (notification test timing)
      # https://github.com/serokell/deploy-rs/pull/404 (canonical macOS watcher paths)
      url = "github:serokell/deploy-rs/16901271e5b30b591e56f7a84f25f186fb20f3e1";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-anywhere = {
      url = "github:nix-community/nixos-anywhere";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.disko.follows = "disko";
      inputs.nixos-stable.follows = "nixpkgs";
    };
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    scauth = {
      url = "github:ETeissonniere/scauth.nix";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.nix-darwin.follows = "nix-darwin";
      inputs.home-manager.follows = "home-manager";
    };
    nix-homebrew.url = "github:zhaofengli/nix-homebrew";
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };
  };

  outputs = inputs: import ./lib/mkFlake.nix { inherit inputs; };
}
