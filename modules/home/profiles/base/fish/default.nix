{ ... }:
{
  imports = [ ./prompt.nix ];

  programs.fish = {
    enable = true;
    functions.fish_greeting = "";
    shellInit = ''
      fish_add_path --prepend --path "$HOME/.local/bin"
    '';
    interactiveShellInit = ''
      bind ctrl-r history-pager
    '';
    shellAbbrs = {
      ls = "eza --icons=auto --hyperlink=auto";
      ll = "eza -lh --group-directories-first --icons=auto --hyperlink=auto";
      la = "eza -a --group-directories-first --icons=auto --hyperlink=auto";
    };
  };

  home.persistence = {
    directories = [ ".local/share/fish" ];
    # Shell history can hold pasted secrets.
    backup.exclude = [ ".local/share/fish" ];
  };

  programs.eza = {
    enable = true;
    enableFishIntegration = false;
  };
  programs.zoxide = {
    enable = true;
    enableFishIntegration = true;
    options = [ "--cmd cd" ];
  };
}
