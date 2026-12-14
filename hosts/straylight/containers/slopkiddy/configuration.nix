{
  imports = [
    ./inference.nix
    ./webui.nix
  ];
  nixpkgs.config.allowUnfree = true;
}
