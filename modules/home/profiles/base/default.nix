{ pkgs, ... }:
{
  imports = [ ./fish ];

  home.packages = with pkgs; [
    httpie
    jq
    viu
  ];

  programs.neovim = {
    enable = true;
    defaultEditor = true;
  };

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings."*" = {
      ForwardAgent = false;
      AddKeysToAgent = "yes";
    };
  };
}
