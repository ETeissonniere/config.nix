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

  slopkiddyModels = lib.concatMapAttrs (
    name: spec:
    builtins.listToAttrs (
      map (preset: {
        name = "${name}-${toString preset.context}K";
        value = {
          context_length = preset.context * 1024;
        };
      }) spec.presets
    )
  ) (import ../slopkiddy/models.nix);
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
      model = {
        provider = "slopkiddy";
        default = "Qwen4-35B-A3B-Heretic-128K";
      };
      providers.slopkiddy = {
        base_url = "https://slopkiddy.teiss.org/upstream/text/v1";
        api_key = "local";
        models = slopkiddyModels;
      };
      image_gen = {
        provider = "openai";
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
