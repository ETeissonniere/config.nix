{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [ inputs.self.homeModules.profiles.coding ];

  # For managing secrets in this repo.
  home.packages = [
    pkgs.age
    inputs.agenix-rekey.packages.${pkgs.stdenv.hostPlatform.system}.default
  ]
  ++ lib.optionals pkgs.stdenv.hostPlatform.isDarwin [ pkgs.age-plugin-se ];

  programs.ghostty = {
    enable = true;
    settings = {
      command = lib.mkDefault (lib.getExe config.programs.fish.package);
      auto-update = "off";
      theme = "Ayu Mirage";
      font-size = 14;
      background-opacity = 0.85;
      background-blur = 20;
      window-padding-x = 16;
      window-padding-y = 16;
      keybind = "shift+enter=text:\\x1b\\r";
      shell-integration-features = "sudo,ssh-terminfo,ssh-env";
    };
  };

  programs.zed-editor = {
    enable = true;
    userSettings.telemetry = {
      diagnostics = false;
      metrics = false;
    };
    extensions = [
      "git-firefly"
      "just"
      "nix"
      "toml"
    ];
  };
}
