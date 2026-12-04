{
  imports = [
    ./services/open-webui
    ./services/stable-diffusion-cpp
    ./services/llama-cpp
    ./services/llama-swap
    ./inference.nix
    ./webui.nix
  ];
  nixpkgs.config.allowUnfree = true;
  networking.hostName = "slopkiddy";
}
