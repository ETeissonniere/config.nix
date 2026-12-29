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
  transcribe = pkgs.writeShellApplication {
    name = "transcribe";
    runtimeInputs = with pkgs; [
      curl
      ffmpeg-headless
      jq
    ];
    text = ''
      ffmpeg -nostdin -loglevel error -i "$1" -ac 1 -ar 16000 -f wav - |
        curl --silent --show-error --fail-with-body \
          --form 'file=@-;filename=audio.wav' \
          --form model=Qwen3-ASR-1.7B \
          --form response_format=json \
          https://slopkiddy.teiss.org/v1/audio/transcriptions |
        jq --exit-status --raw-output .text
    '';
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
      stt = {
        provider = "slopkiddy";
        providers.slopkiddy = {
          type = "command";
          command = "${lib.getExe transcribe} {input_path}";
        };
      };
    };
  };

  systemd.services.hermes-agent.environment.XDG_DATA_DIRS =
    lib.makeSearchPath "share" desktopDataPackages;
}
