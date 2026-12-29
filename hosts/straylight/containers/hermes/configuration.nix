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
  # parakeet-cli aborts while loading models with the ggml nixpkgs shares from llama-cpp.
  whisper-cpp = (pkgs.whisper-cpp.override { withSDL = false; }).overrideAttrs (old: {
    propagatedBuildInputs = [ ];
    cmakeFlags =
      old.cmakeFlags
      ++ [ (lib.cmakeBool "WHISPER_USE_SYSTEM_LLAMA" false) ]
      ++ map (feature: lib.cmakeBool "GGML_${feature}" true) [
        "AVX2"
        "AVX512"
        "AVX512_VNNI"
        "BMI2"
        "F16C"
        "FMA"
      ];
  });
  parakeetUltra = pkgs.fetchurl {
    url = "https://huggingface.co/adebimpe1/parakeet-ultra-ggml/resolve/59d8902bd4bf48af8d30608c45a3eba9d159c048/ggml-parakeet-ultra-0.6b-q8_0.bin";
    sha256 = "fa28ec8c6afd9893da9829ec9f2fa908a60bc0fbebd37fd60bbd2f0953076fb2";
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
        provider = "parakeet";
        providers.parakeet = {
          type = "command";
          command = "${lib.getExe' whisper-cpp "parakeet-cli"} --threads 12 --model ${parakeetUltra} --file {input_path}";
        };
      };
    };
  };

  systemd.services.hermes-agent.environment.XDG_DATA_DIRS =
    lib.makeSearchPath "share" desktopDataPackages;
}
