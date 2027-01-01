{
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
    {
      # GUI launches can lack NIX_SSL_CERT_FILE, which the nixpkgs wrapper uses for system roots.
      programs.claude-code.settings.env.CLAUDE_CODE_CERT_STORE = "bundled";

      programs.ghostty.package = null;
      programs.zed-editor.package = null;
    }
  ];

  homebrew.casks = [
    "bambu-studio"
    "claude-duet"
    "steam"
    "t3-code"
    "whatsapp"
  ];

  homebrew.masApps = {
    "Flighty" = 1358823008;
    "Keynote" = 361285480;
    "Numbers" = 361304891;
    "Pages" = 361309726;
    "uBlock Origin Lite" = 6745342698;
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
