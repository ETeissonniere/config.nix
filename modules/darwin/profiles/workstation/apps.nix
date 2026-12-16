{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  hermesDesktop =
    let
      stubHermes = pkgs.writeShellScriptBin "hermes" ''
        echo "Local Hermes runtime is disabled; connect to https://hermes.teiss.org." >&2
        exit 1
      '';
      unwrapped = inputs.hermes-agent.packages.${pkgs.stdenv.hostPlatform.system}.desktop.override {
        hermesAgent = stubHermes;
      };
    in
    pkgs.symlinkJoin {
      name = "hermes-desktop-${unwrapped.version}";
      paths = [ unwrapped ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        app="$out/Applications/Hermes.app"
        mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
        ln -s "${unwrapped}/share/icons/hicolor/1024x1024/apps/hermes.png" "$app/Contents/Resources/icon.png"
        makeWrapper "${unwrapped}/bin/hermes-desktop" "$app/Contents/MacOS/Hermes"
        cat > "$app/Contents/Info.plist" <<EOF
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
          <key>CFBundleDevelopmentRegion</key>
          <string>en</string>
          <key>CFBundleExecutable</key>
          <string>Hermes</string>
          <key>CFBundleIconFile</key>
          <string>icon.png</string>
          <key>CFBundleIdentifier</key>
          <string>com.nousresearch.hermes.desktop</string>
          <key>CFBundleInfoDictionaryVersion</key>
          <string>6.0</string>
          <key>CFBundleName</key>
          <string>Hermes</string>
          <key>CFBundlePackageType</key>
          <string>APPL</string>
          <key>CFBundleShortVersionString</key>
          <string>${unwrapped.version}</string>
        </dict>
        </plist>
        EOF
      '';
    };
in
{
  environment.systemPackages = with pkgs; [
    container
    ghostty-bin
    hermesDesktop
    zed-editor
  ];

  home-manager.sharedModules = [
    (
      { config, lib, ... }:
      let
        mergeJson = import ../../../../lib/merge-json.nix { inherit lib pkgs; };
        applicationSupport = "${config.home.homeDirectory}/Library/Application Support";
        dns = import ../../../../lib/dns.nix;
      in
      {
        programs.codex.settings.desktop.mac-menu-bar-enabled = false;

        # GUI launches can lack NIX_SSL_CERT_FILE, which the nixpkgs wrapper uses for system roots.
        programs.claude-code.settings.env.CLAUDE_CODE_CERT_STORE = "bundled";

        # One more store path for this JSON exceeds Armitage's Darwin sandbox profile limit.
        home.activation.claudeMenuBar = lib.hm.dag.entryAfter [ "linkGeneration" ] (
          mergeJson "${applicationSupport}/Claude/claude_desktop_config.json" {
            preferences.menuBarEnabled = false;
          }
        );

        home.activation.hermesRemote = lib.hm.dag.entryAfter [ "linkGeneration" ] (
          mergeJson "${applicationSupport}/Hermes/connection.json" {
            mode = "remote";
            remote = {
              url = "https://hermes.teiss.org";
              authMode = "oauth";
            };
          }
        );

        home.activation.chromeLocalState = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          # Chrome caches Local State and may overwrite changes when it quits.
          if /usr/bin/pgrep -qx -u "$UID" 'Google Chrome'; then
            echo "Quit Google Chrome and reapply the configuration to update its Local State settings."
          else
            ${mergeJson "${applicationSupport}/Google/Chrome/Local State" {
              glic.launcher_enabled = false;
              # Automatic mode falls back to the system resolver when chiba is out of reach.
              dns_over_https = {
                mode = "automatic";
                templates = "https://${dns.dotName}/dns-query";
              };
            }}
          fi
        '';

        home.activation.hexDockIcon = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          if [ -x /Applications/Hex.app/Contents/MacOS/hex ]; then
            run /Applications/Hex.app/Contents/MacOS/hex settings apply - <<< '{"show_dock_icon":false}'
          fi
        '';

        programs.ghostty.package = null;
        programs.zed-editor.package = null;
      }
    )
  ];

  system.defaults.CustomUserPreferences."com.google.GeminiMacOS.shareddata".statusBar_showInMenuBar =
    false;

  nix-homebrew.taps."anomalyco/homebrew-tap" = inputs.homebrew-anomalyco;

  homebrew.casks = [
    "anomalyco/tap/hex"
    "bambu-studio"
    "chatgpt"
    "claude"
    "claude-duet"
    "google-chrome"
    "google-gemini"
    "steam"
    "t3-code"
  ];

  homebrew.masApps = {
    "Flighty" = 1358823008;
    "Keynote" = 361285480;
    "Numbers" = 361304891;
    "Pages" = 361309726;
    "Xcode" = 497799835;
  };

  # postActivation runs after Homebrew has installed or upgraded Xcode.
  system.activationScripts.postActivation.text = lib.mkAfter ''
    echo "Setting up Xcode..."
    if [ "$(/usr/bin/xcode-select --print-path)" != /Applications/Xcode.app/Contents/Developer ]; then
      /usr/bin/xcode-select --switch /Applications/Xcode.app/Contents/Developer
    fi

    if ! /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild -checkFirstLaunchStatus; then
      /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild -runFirstLaunch
    fi
  '';
}
