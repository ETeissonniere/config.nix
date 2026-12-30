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
  nixpkgs = inputs.nixpkgs.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  whisper-cpp =
    (nixpkgs.whisper-cpp.override {
      # OpenBLAS makes parakeet-cli several times slower than ggml's own CPU backend.
      llama-cpp = nixpkgs.llama-cpp.override { blasSupport = false; };
    }).overrideAttrs
      (old: {
        patches = old.patches ++ [
          # whisper.cpp 1.9.5 aborts when it runs a Parakeet model with a recent ggml.
          (pkgs.fetchpatch2 {
            url = "https://github.com/ggml-org/whisper.cpp/commit/b1535f5fb163f4443804888f7be980621226cb15.patch?full_index=1";
            hash = "sha256-mMKZjZyuOcrUJI+XyxbG+7gEa3ryLw9z2lcrCpFDIKk=";
          })
        ];
      });
  parakeetUltra = pkgs.fetchurl {
    urls = [
      "https://huggingface.co/adebimpe1/parakeet-ultra-ggml/resolve/59d8902bd4bf48af8d30608c45a3eba9d159c048/ggml-parakeet-ultra-0.6b-q8_0.bin"
      "https://huggingface.co/LaToucheCarre/LaToucheCarre-Voix-L-Parakeet-Ultra-0.6B-Q8_0-GGML/resolve/7cf953064120cec988bbf1892587a6e37668108b/ggml-parakeet-ultra-0.6b-q8_0.bin"
    ];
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
      stt = {
        provider = "parakeet";
        language = "";
        providers.parakeet = {
          type = "command";
          command = "${lib.getExe' whisper-cpp "parakeet-cli"} --threads 12 --model ${parakeetUltra} --file {input_path}";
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
