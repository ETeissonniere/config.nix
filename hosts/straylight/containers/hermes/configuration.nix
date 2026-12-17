{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  desktopDataPackages = with pkgs; [
    adwaita-icon-theme
    gnome-themes-extra
    hicolor-icon-theme
    xfce4-panel
    xfce4-settings
    xfce4-terminal
    xfconf
    xfdesktop
    xfwm4
  ];
in
{
  imports = [ inputs.hermes-agent.nixosModules.default ];

  fonts.enableDefaultPackages = true;

  services.hermes-agent = {
    enable = true;
    extraPackages = with pkgs; [
      chromium
      curl
      dbus
      imagemagick
      jq
      pandoc
      poppler-utils
      rsync
      setxkbmap
      tigervnc
      typst
      uv
      xauth
      xdpyinfo
      xfce4-panel
      xfce4-settings
      xfce4-terminal
      xfconf
      xfdesktop
      xfwm4
      xprop
      xset
      xsetroot
    ];
    settings = {
      webapp = {
        enabled = true;
        host = "0.0.0.0";
        public_url = "https://hermes.teiss.org";
      };
      dashboard.oauth.self_hosted = {
        issuer = "https://auth.teiss.org";
        client_id = "993a2502-00ed-4429-b6f0-a2e39296c07e";
      };
      providers.slopkiddy = {
        name = "Slopkiddy";
        base_url = "https://slopkiddy.teiss.org/upstream/text/v1";
        api_key = "local";
        api_mode = "chat_completions";
      };
      image_gen = {
        provider = "openai";
        model = "sd-cpp-local";
        openai = {
          provider = "slopkiddy";
          base_url = "https://slopkiddy.teiss.org/upstream/images/v1";
          model = "sd-cpp-local";
        };
      };
    };
  };

  systemd.services.hermes-agent.environment.XDG_DATA_DIRS =
    lib.makeSearchPath "share" desktopDataPackages;
}
