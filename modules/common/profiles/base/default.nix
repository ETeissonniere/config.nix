{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [ inputs.self.lib.commonModules.me ];

  environment.systemPackages = [
    pkgs.just
    pkgs.nh
  ];
  environment.variables.DO_NOT_TRACK = "1";
  environment.etc."environment.d/90-do-not-track.conf" = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    text = "DO_NOT_TRACK=1\n";
  };

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  # cache.nixos.org skips unfree packages, so without this every nixpkgs bump
  # rebuilds the CUDA stack behind Straylight's PyTorch services from source.
  nix.settings.extra-substituters = [ "https://cache.nixos-cuda.org" ];
  nix.settings.extra-trusted-public-keys = [
    "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
  ];
  nix.gc = {
    automatic = true;
    options = "--delete-older-than 30d";
  };

  programs.fish.enable = true;
  users.users.${config.me.username}.shell = pkgs.fish;
  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    extraSpecialArgs = { inherit inputs; };
    sharedModules = [ inputs.self.homeModules.profiles.base ];
  };
}
