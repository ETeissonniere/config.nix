{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
{
  environment.systemPackages = with pkgs; [
    container
    ghostty-bin
    zed-editor
  ];

  home-manager.sharedModules = [
    (
      { config, lib, ... }:
      {
        programs.codex.settings.desktop.mac-menu-bar-enabled = false;

        # GUI launches can lack NIX_SSL_CERT_FILE, which the nixpkgs wrapper uses for system roots.
        programs.claude-code.settings.env.CLAUDE_CODE_CERT_STORE = "bundled";

        # One more store path for this JSON exceeds Armitage's Darwin sandbox profile limit.
        home.activation.claudeMenuBar = lib.hm.dag.entryAfter [ "linkGeneration" ] (
          "("
          + lib.hm.generators.mkImpureConfigMerger {
            inherit pkgs;
            format = "json";
            empty = "{}";
            path = "${config.home.homeDirectory}/Library/Application Support/Claude/claude_desktop_config.json";
            staticSettings = "/dev/stdin";
            jqOperation = "$dynamic * $static";
            mode = "600";
          }
          + '') <<< '{"preferences":{"menuBarEnabled":false}}' ''
        );

        home.activation.chromeLocalState =
          let
            localState = "${config.home.homeDirectory}/Library/Application Support/Google/Chrome/Local State";
            dns = import ../../../../lib/dns.nix;
            settings = {
              glic.launcher_enabled = false;
              # Automatic mode falls back to the system resolver when chiba is out of reach.
              dns_over_https = {
                mode = "automatic";
                templates = "https://${dns.dotName}/dns-query";
              };
            };
          in
          lib.hm.dag.entryAfter [ "writeBoundary" ] ''
            # Chrome caches Local State and may overwrite changes when it quits.
            if /usr/bin/pgrep -qx -u "$UID" 'Google Chrome'; then
              echo "Quit Google Chrome and reapply the configuration to update its Local State settings."
            else
              (
                ${lib.hm.generators.mkImpureConfigMerger {
                  inherit pkgs;
                  format = "json";
                  empty = "{}";
                  path = localState;
                  staticSettings = "/dev/stdin";
                  jqOperation = "$dynamic * $static";
                  mode = "600";
                }}
              ) <<< ${lib.escapeShellArg (builtins.toJSON settings)}
            fi
          '';

        home.activation.hexDockIcon = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          if [ -x /Applications/Hex.app/Contents/MacOS/hex ]; then
            run /Applications/Hex.app/Contents/MacOS/hex settings apply - <<< '{"show_dock_icon":false}'
          fi
        '';
      }
    )
    {
      programs.ghostty.package = null;
      programs.rex = {
        enable = true;
        package = null;
      };
      programs.zed-editor.package = null;
    }
  ];

  programs.mac-default-browser = {
    enable = true;
    browser = "chrome";
  };

  system.defaults.CustomUserPreferences."com.google.GeminiMacOS.shareddata".statusBar_showInMenuBar =
    false;

  system.defaults.CustomUserPreferences."com.superlogical.rex" = {
    "Workspace.cursorShadersEnabled" = true;
    "Workspace.cursorShader" = "warp";
    "Workspace.terminalCursorStyle" = "bar";
  };

  nix-homebrew.taps."anomalyco/homebrew-tap" = inputs.homebrew-anomalyco;

  homebrew.casks = [
    "anomalyco/tap/hex"
    "bambu-studio"
    "chatgpt"
    "claude"
    "claude-duet"
    "google-chrome"
    "google-gemini"
    "rex-app"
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
  system.activationScripts.postActivation.text = lib.mkIf (config.homebrew.masApps ? Xcode) ''
    echo "Setting up Xcode..."
    if [ "$(/usr/bin/xcode-select --print-path)" != /Applications/Xcode.app/Contents/Developer ]; then
      /usr/bin/xcode-select --switch /Applications/Xcode.app/Contents/Developer
    fi

    if ! /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild -checkFirstLaunchStatus; then
      /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild -runFirstLaunch
    fi
  '';
}
