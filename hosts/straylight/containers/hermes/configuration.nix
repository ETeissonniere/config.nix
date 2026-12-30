{
  config,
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
  financeSettings =
    removeAttrs config.services.hermes-agent.settings [
      "dashboard"
      "webapp"
    ]
    // {
      mcp_servers.ynab = {
        url = "https://api.ynab.com/mcp";
        auth = "oauth";
      };
    };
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
    hermesHomeFiles."profiles/finance/config.yaml" = builtins.toJSON financeSettings;
    settings = {
      browser.executable_path = lib.getExe pkgs.chromium;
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
        base_url = "https://slopkiddy.teiss.org/v1";
        api_key = "local";
      };
      image_gen = {
        provider = "openai";
        openai = {
          provider = "slopkiddy";
          base_url = "https://slopkiddy.teiss.org/v1";
          model = "Qwen-Image-2.1-Turbo";
        };
      };
    };
  };

  systemd.tmpfiles.rules =
    map (dir: "d /var/lib/hermes/.hermes/profiles/finance/${dir} 0700 hermes hermes -")
      [
        "cron"
        "logs"
        "memories"
        "sessions"
      ];

  systemd.services.hermes-agent.environment.XDG_DATA_DIRS =
    lib.makeSearchPath "share" desktopDataPackages;
}
